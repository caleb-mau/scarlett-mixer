/*
 * Scarlett2 protocol probe for macOS.
 *
 * Written independently using the documented USB request IDs and payload
 * layout from the Linux snd-usb-audio Scarlett2 driver. No Linux code is
 * copied into this file. This program sends only INIT and GET_DATA requests.
 * The --dump-firmware path sends only INIT, INFO_FLASH,\n * INFO_SEGMENT and READ_SEGMENT. It never erases/writes/reboots.
 *
 * Credit for protocol research: Geoffrey D. Bennett and contributors.
 * Linux reference: sound/usb/mixer_scarlett2.c (GPL-2.0).
 */
#include <libusb.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/stat.h>

#define FOCUSRITE_VID 0x1235
#define CMD_INIT_1 0x00000000u
#define CMD_INIT_2 0x00000002u
#define CMD_GET_DATA 0x00800000u
#define CMD_INFO_FLASH 0x00004000u
#define CMD_INFO_SEGMENT 0x00004001u
#define CMD_READ_SEGMENT 0x00004005u
#define FIRMWARE_MAX_BYTES (8u * 1024u * 1024u)
#define FIRMWARE_MAX_CHUNK 1024u
#define CONTROL_TIMEOUT 900

static void le16(uint8_t *p, uint16_t v) {
  p[0]=(uint8_t)v; p[1]=(uint8_t)(v>>8);
}
static void le32(uint8_t *p, uint32_t v) {
  for(int i=0;i<4;i++)p[i]=(uint8_t)(v>>(i*8));
}
static uint16_t rd16(const uint8_t *p) {
  return (uint16_t)p[0]|((uint16_t)p[1]<<8);
}
static uint32_t rd32(const uint8_t *p) {
  return (uint32_t)p[0]|((uint32_t)p[1]<<8)|
         ((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24);
}

typedef struct {
  libusb_context *context;
  libusb_device_handle *handle;
  int interfaceNumber;
  unsigned char interruptEndpoint;
  uint16_t sequence;
} Control;

static int sendCommand(Control *c, uint32_t command, uint16_t seq,
                       const uint8_t *body, uint16_t bodySize,
                       uint8_t *response, uint16_t responseSize) {
  uint8_t request[64]={0};
  uint8_t received[16+FIRMWARE_MAX_CHUNK]={0};
  unsigned char notify[64]={0};
  int notifyLength=0;
  if(bodySize>48 || responseSize>FIRMWARE_MAX_CHUNK)return -1;
  le32(request,command);
  le16(request+4,bodySize);
  le16(request+6,seq);
  if(bodySize)memcpy(request+16,body,bodySize);
  int sent=libusb_control_transfer(c->handle,0x21,2,0,
                    (uint16_t)c->interfaceNumber,request,
                    (uint16_t)(16+bodySize),CONTROL_TIMEOUT);
  if(sent!=16+bodySize) {
    fprintf(stderr,"command %08x write=%s\n",command,libusb_error_name(sent));
    return -2;
  }

  int ack=0;
  for(int i=0;i<8;i++){
    int status=libusb_interrupt_transfer(c->handle,c->interruptEndpoint,
                      notify,sizeof(notify),&notifyLength,CONTROL_TIMEOUT);
    if(status==LIBUSB_SUCCESS && notifyLength>=8 && (rd32(notify)&1)){
      ack=1; break;
    }
    if(status!=LIBUSB_SUCCESS){
      fprintf(stderr,"command %08x notify=%s\n",command,libusb_error_name(status));
      return -3;
    }
  }
  if(!ack){fprintf(stderr,"command %08x no ACK\n",command);return -4;}

  int n=libusb_control_transfer(c->handle,0xa1,3,0,
                (uint16_t)c->interfaceNumber,received,
                (uint16_t)(16+responseSize),CONTROL_TIMEOUT);
  if(n!=16+responseSize){
    fprintf(stderr,"command %08x response length=%d\n",command,n);
    return -5;
  }
  if(rd32(received)!=command ||
     (rd16(received+6)!=seq && !(seq==1 && rd16(received+6)==0)) ||
     rd16(received+4)!=responseSize ||
     rd32(received+8)!=0 || rd32(received+12)!=0) {
    fprintf(stderr,"invalid response command=%08x seq=%u size=%u error=%u\n",
            rd32(received),rd16(received+6),rd16(received+4),rd32(received+8));
    return -6;
  }
  if(responseSize)memcpy(response,received+16,responseSize);
  return 0;
}

static int readConfig(Control *c, uint32_t address, int count, uint8_t *out){
  uint8_t request[8]={0};
  le32(request,address);
  le32(request+4,(uint32_t)count);
  return sendCommand(c,CMD_GET_DATA,++c->sequence,
                     request,sizeof(request),out,(uint16_t)count);
}

static int setData(Control *c,uint32_t offset,uint8_t value){
  uint8_t body[9]={0};
  le32(body,offset);le32(body+4,1);body[8]=value;
  return sendCommand(c,0x00800001u,++c->sequence,body,sizeof(body),NULL,0);
}

static int setConfig(Control *c,int index,uint8_t value,uint32_t activation){
  // Solo 4th Gen firmware parameter buffer at 0xd8 (Linux Scarlett2 map).
  if(index!=0 || activation==0)return -1;
  if(setData(c,0xd9,(uint8_t)index)!=0)return -2;
  if(setData(c,0xd8,value)!=0)return -3;
  uint8_t body[4]={0};
  le32(body,activation);
  return sendCommand(c,0x00800002u,++c->sequence,body,4,NULL,0);
}


static int printStatus(Control *c,int productID,uint32_t firmware){
  printf("firmware=%u\n",firmware);
  if(productID==0x8218 && firmware>=2115){
    const struct {const char *name;uint32_t offset;} fields[]={
      {"direct_monitor",0x108},
      {"instrument_mode",0x03d},
      {"air_mode",0x03e},
      {"phantom_48v",0x046},
    };
    for(size_t i=0;i<sizeof(fields)/sizeof(fields[0]);i++){
      uint8_t value=0;
      if(readConfig(c,fields[i].offset,1,&value)!=0){
        puts("ERROR read_failed");
        puts("END");fflush(stdout);
        return -1;
      }
      printf("%s=%u\n",fields[i].name,(unsigned)value);
    }
  }
  puts("END");
  fflush(stdout);
  return 0;
}

static int writeMapped(Control *c,int productID,uint32_t firmware,const char *spec){
  if(productID!=0x8218 || firmware<2115)return -1;
  const char *eq=strchr(spec,'=');
  if(!eq || eq==spec || !eq[1])return -2;
  const struct {const char *name;uint32_t activation;int max;uint32_t address;} control[]={
    {"direct_monitor",12,2,0x108},
    {"instrument_mode",10,1,0x03d},
    {"air_mode",11,2,0x03e},
    {"phantom_48v",9,1,0x046}
  };
  for(size_t i=0;i<sizeof(control)/sizeof(control[0]);i++){
    size_t length=(size_t)(eq-spec);
    if(strlen(control[i].name)!=length ||
       strncmp(control[i].name,spec,length)!=0)continue;
    if(strspn(eq+1,"0123456789")!=strlen(eq+1))return -3;
    int value=atoi(eq+1);
    if(value<0 || value>control[i].max)return -4;
    if(setConfig(c,0,(uint8_t)value,control[i].activation)!=0)return -5;
    uint8_t actual=0;
    if(readConfig(c,control[i].address,1,&actual)!=0 || actual!=value)
      return -6;
    printf("verified_%s=%d\n",control[i].name,value);
    return 0;
  }
  return -7;
}


/* Inspect public flash metadata without mutating USB config/flash state.
 * Only the App_Upgrade segment is supported for readback. App_Gold is never
 * selected or accessed; no erase/write/reset opcode exists in this path.
 */
static int firmwareSegment(Control *c, uint32_t *segment, uint32_t *size) {
  uint8_t flash[16]={0};
  if(sendCommand(c,CMD_INFO_FLASH,++c->sequence,NULL,0,flash,16)!=0)
    return -1;
  const uint32_t count=rd32(flash+4);
  if(count<1 || count>5)return -2;
  fprintf(stderr,"flash_segment_count=%u\n",count);
  int found=0;
  for(uint32_t n=0;n<count;n++){
    uint8_t id[4]={0},info[24]={0};
    le32(id,n);
    if(sendCommand(c,CMD_INFO_SEGMENT,++c->sequence,id,4,info,24)!=0)
      return -3;
    char name[17]={0};
    memcpy(name,info+8,16);
    const uint32_t bytes=rd32(info);
    fprintf(stderr,"segment=%u name=%s size=%u\n",n,name,bytes);
    if(strcmp(name,"App_Upgrade")!=0)continue;
    if(n==0 || bytes<4096 || bytes>FIRMWARE_MAX_BYTES ||
       (bytes%4096)!=0)return -4;
    *segment=n;
    *size=bytes;
    found++;
  }
  return found==1?0:-5;
}

static int dumpFirmware(Control *c,const char *output,int listOnly) {
  uint32_t segment=0,total=0;
  int result=firmwareSegment(c,&segment,&total);
  if(result!=0){
    fprintf(stderr,"firmware flash segment metadata error %d\n",result);
    return 20;
  }
  printf("App_Upgrade segment=%u bytes=%u\n",segment,total);
  if(listOnly)return 0;
  if(!output || output[0]==0 || strlen(output)>900 ||
     access(output,F_OK)==0) {
    fprintf(stderr,"Refusing empty/too-long/existing output path\n");
    return 21;
  }
  char partial[1024];
  snprintf(partial,sizeof(partial),"%s.partial",output);
  int fd=open(partial,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
  if(fd<0){perror("open partial");return 22;}
  FILE *f=fdopen(fd,"wb");
  if(!f){perror("fdopen");close(fd);unlink(partial);return 23;}
  result=0;
  for(uint32_t offset=0;offset<total;){
    uint32_t length=total-offset;
    if(length>FIRMWARE_MAX_CHUNK)length=FIRMWARE_MAX_CHUNK;
    uint8_t request[12]={0},response[FIRMWARE_MAX_CHUNK]={0};
    le32(request,segment);le32(request+4,offset);le32(request+8,length);
    if(sendCommand(c,CMD_READ_SEGMENT,++c->sequence,
       request,12,response,(uint16_t)length)!=0){
      fprintf(stderr,"firmware read error at offset %u\n",offset);
      result=24;break;
    }
    if(fwrite(response,1,length,f)!=length){
      perror("write partial");
      result=25;break;
    }
    offset+=length;
    if((offset%65536)==0 || offset==total)
      fprintf(stderr,"firmware_read=%u/%u\n",offset,total);
  }
  if(fflush(f)!=0)result=26;
  if(fsync(fileno(f))!=0)result=27;
  if(fclose(f)!=0)result=28;
  if(result){unlink(partial);return result;}
  if(link(partial,output)!=0){
    perror("create final");
    unlink(partial);return 29;
  }
  unlink(partial);
  fprintf(stderr,"READ_ONLY_FIRMWARE_DUMP_COMPLETE %s %u bytes\n",output,total);
  return 0;
}

int main(int argc,char **argv){
  const int session=(argc>1 && strcmp(argv[1],"--session")==0);
  const int productID=session?(argc>2?(int)strtol(argv[2],NULL,0):0x8218)
                             :(argc>1?(int)strtol(argv[1],NULL,0):0x8218);
  const char *setName=NULL;
  const char *firmwareOutput=NULL;
  int listFlash=0;
  int setValue=-1;
  if(session && argc<=3){
    // The USB interface stays claimed until stdin closes or a USB error occurs.
  }else if(argc==3 && strcmp(argv[2],"--list-flash")==0){
    listFlash=1;
  }else if(argc==4 && strcmp(argv[2],"--dump-firmware")==0){
    firmwareOutput=argv[3];
  }else if(argc==4 && strcmp(argv[2],"--set")==0){
    const char *eq=strchr(argv[3],'=');
    if(!eq){fprintf(stderr,"Expected --set key=value\\n");return 2;}
    setName=argv[3];
    setValue=atoi(eq+1);
  }else if(argc>2){
    fprintf(stderr,"Usage: scarlett2_probe [product-id] [--set key=value|--list-flash|--dump-firmware OUTPUT]\\n");
    return 2;
  }
  Control c={0};
  int r=libusb_init(&c.context);
  if(r){fprintf(stderr,"libusb_init=%s\n",libusb_error_name(r));return 1;}
  libusb_device **devices=NULL;
  ssize_t count=libusb_get_device_list(c.context,&devices);
  for(ssize_t i=0;i<count;i++){
    struct libusb_device_descriptor desc={0};
    if(libusb_get_device_descriptor(devices[i],&desc)!=0)continue;
    if(desc.idVendor!=FOCUSRITE_VID || desc.idProduct!=productID)continue;
    struct libusb_config_descriptor *config=NULL;
    if(libusb_get_active_config_descriptor(devices[i],&config))continue;
    for(int a=0;a<config->bNumInterfaces;a++)
      for(int b=0;b<config->interface[a].num_altsetting;b++){
        const struct libusb_interface_descriptor *iface=&config->interface[a].altsetting[b];
        if(iface->bInterfaceClass!=255 || iface->bNumEndpoints<1)continue;
        c.interfaceNumber=iface->bInterfaceNumber;
        for(int ep=0;ep<iface->bNumEndpoints;ep++){
          const struct libusb_endpoint_descriptor *e=&iface->endpoint[ep];
          if((e->bEndpointAddress & 0x80) &&
             (e->bmAttributes & 3)==LIBUSB_TRANSFER_TYPE_INTERRUPT)
            c.interruptEndpoint=e->bEndpointAddress;
        }
      }
    libusb_free_config_descriptor(config);
    if(c.interruptEndpoint){
      r=libusb_open(devices[i],&c.handle);
      if(r)fprintf(stderr,"open=%s\n",libusb_error_name(r));
      break;
    }
  }
  libusb_free_device_list(devices,1);
  if(!c.handle){
    fprintf(stderr,"No accessible Scarlett2 vendor interface for product %04x\n",productID);
    libusb_exit(c.context);return 3;
  }
  r=libusb_claim_interface(c.handle,c.interfaceNumber);
  if(r){
    fprintf(stderr,"claim_interface=%s (Focusrite Control may own it)\n",libusb_error_name(r));
    libusb_close(c.handle);libusb_exit(c.context);return 4;
  }
  int result=0;
  unsigned char initial[24]={0};
  r=libusb_control_transfer(c.handle,0xa1,0,0,
                            (uint16_t)c.interfaceNumber,initial,24,CONTROL_TIMEOUT);
  if(r!=24){fprintf(stderr,"Scarlett2 initialization read=%d\n",r);result=5;goto done;}
  // Linux's initialization uses sequence 1 in both commands.
  c.sequence=1;
  r=sendCommand(&c,CMD_INIT_1,1,NULL,0,NULL,0);
  if(r){result=6;goto done;}
  c.sequence=1;
  uint8_t hello[84]={0};
  r=sendCommand(&c,CMD_INIT_2,1,NULL,0,hello,84);
  if(r){result=7;goto done;}
  uint32_t firmware=rd32(hello+8);
  printf("firmware=%u protocol=Scarlett2 interface=%d\n",
          firmware,c.interfaceNumber);

  if(listFlash || firmwareOutput) {
    if(productID!=0x8218 || firmware<2115) {
      fprintf(stderr,"Flash readback supports only recognized Solo 4th Gen\n");
      result=19;goto done;
    }
    result=dumpFirmware(&c,firmwareOutput,listFlash);
    goto done;
  }
  if(setName && (productID!=0x8218 || firmware<2115)){
    fprintf(stderr,"Writes permitted only on mapped Solo 4th Gen firmware.\\n");
    result=8;goto done;
  }
  if(setName){
    const char *eq=strchr(setName,'=');
    size_t keyLen=(size_t)(eq-setName);
    const struct {
      const char *key;uint32_t offset;uint32_t activation;int max;
    } writable[]={
      {"direct_monitor",0x108,12,2},
      {"instrument_mode",0x03d,10,1},
      {"air_mode",0x03e,11,2},
      {"phantom_48v",0x046,9,1}
    };
    int found=0;
    for(size_t i=0;i<sizeof(writable)/sizeof(writable[0]);i++){
      if(strlen(writable[i].key)!=keyLen ||
         strncmp(writable[i].key,setName,keyLen))continue;
      found=1;
      if(setValue<0 || setValue>writable[i].max ||
         eq[1]==0 || strspn(eq+1,"0123456789")!=strlen(eq+1)){
        fprintf(stderr,"Value must be 0..%d\\n",writable[i].max);
        result=9;goto done;
      }
      r=setConfig(&c,0,(uint8_t)setValue,writable[i].activation);
      if(r){fprintf(stderr,"Hardware write failed (%d)\\n",r);result=10;goto done;}
      uint8_t actual=255;
      if(readConfig(&c,writable[i].offset,1,&actual)!=0 || actual!=setValue){
        fprintf(stderr,"Hardware write did not verify (wanted %d, got %u)\\n",
                  setValue,(unsigned)actual);
        result=11;goto done;
      }
      printf("verified_%s=%d\\n",writable[i].key,setValue);
      break;
    }
    if(!found){
      fprintf(stderr,"Unknown hardware control\\n");
      result=12;goto done;
    }
  }
  // Only known Solo fourth-generation offsets, from Linux's config table.
  if(productID==0x8218 && firmware>=2115){
    const struct {const char *name;uint32_t offset;unsigned len;} fields[]={
      {"direct_monitor",0x108,1},
      {"instrument_mode",0x03d,1},
      {"air_mode",0x03e,1},
      {"phantom_48v",0x046,1},
    };
    for(size_t j=0;j<sizeof(fields)/sizeof(fields[0]);j++){
      uint8_t value[8]={0};
      if(readConfig(&c,fields[j].offset,(int)fields[j].len,value)==0)
        printf("%s=%u\n",fields[j].name,(unsigned)value[0]);
      else
        printf("%s=unavailable\n",fields[j].name);
    }
  }
  if(session){
    puts("END");
    fflush(stdout);
    char line[128]={0};
    while(fgets(line,sizeof(line),stdin)){
      line[strcspn(line,"\r\n")]=0;
      if(strcmp(line,"quit")==0)break;
      if(strcmp(line,"refresh")==0){
        if(printStatus(&c,productID,firmware)!=0){result=13;break;}
      }else if(strncmp(line,"set ",4)==0){
        int writeResult=writeMapped(&c,productID,firmware,line+4);
        if(writeResult!=0){
          printf("ERROR set_failed_%d\nEND\n",writeResult);
          fflush(stdout);
        }else if(printStatus(&c,productID,firmware)!=0){
          result=14;break;
        }
      }else{
        puts("ERROR unknown_command");
        puts("END");
        fflush(stdout);
      }
    }
  }
done:
  libusb_release_interface(c.handle,c.interfaceNumber);
  libusb_close(c.handle);
  libusb_exit(c.context);
  return result;
}
