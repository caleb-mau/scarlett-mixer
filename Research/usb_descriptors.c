/* Read-only libusb device descriptor inquiry. Never claims an interface,
 * issues vendor requests, enters DFU mode, resets, flashes, or changes config.
 */
#include <libusb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static const char *className(unsigned id){
    if(id==0x01) return "Audio";
    if(id==0x03) return "HID";
    if(id==0x0a) return "CDC data";
    if(id==0xfe) return "Application-specific (possible DFU)";
    if(id==0xff) return "Vendor-specific";
    return "Other";
}
int main(int argc,char **argv){
    const int vid=0x1235;
    const int pid=(argc>=2)?(int)strtol(argv[1],NULL,0):0x8218;
    libusb_context *ctx=NULL;
    libusb_device **devices=NULL;
    if(libusb_init(&ctx)!=LIBUSB_SUCCESS)return 2;
    const ssize_t size=libusb_get_device_list(ctx,&devices);
    if(size<0){libusb_exit(ctx);return 3;}
    int found=0;
    for(ssize_t i=0;i<size;i++){
        struct libusb_device_descriptor d;
        if(libusb_get_device_descriptor(devices[i],&d)!=LIBUSB_SUCCESS)continue;
        if(d.idVendor!=vid||d.idProduct!=pid)continue;
        found++;
        printf("USB VID=%04x PID=%04x BCD_DEVICE=%04x CONFIGS=%u DEVICE_CLASS=%02x\n",
               d.idVendor,d.idProduct,d.bcdDevice,d.bNumConfigurations,d.bDeviceClass);
        for(int cfg=0;cfg<d.bNumConfigurations;cfg++){
            struct libusb_config_descriptor *c=NULL;
            if(libusb_get_config_descriptor(devices[i],(uint8_t)cfg,&c)!=LIBUSB_SUCCESS)continue;
            printf(" CONFIG=%u INTERFACES=%u POWER=%umA\n",
                   c->bConfigurationValue,c->bNumInterfaces,2U*c->MaxPower);
            for(int j=0;j<c->bNumInterfaces;j++){
                const struct libusb_interface *iface=&c->interface[j];
                for(int k=0;k<iface->num_altsetting;k++){
                    const struct libusb_interface_descriptor *alt=&iface->altsetting[k];
                    printf("  IFACE=%u ALT=%u CLASS=%02x %s SUBCLASS=%02x PROTOCOL=%02x ENDPOINTS=%u\n",
                           alt->bInterfaceNumber,alt->bAlternateSetting,
                           alt->bInterfaceClass,className(alt->bInterfaceClass),
                           alt->bInterfaceSubClass,alt->bInterfaceProtocol,alt->bNumEndpoints);
                    for(int ep=0;ep<alt->bNumEndpoints;ep++){
                        const struct libusb_endpoint_descriptor *e=&alt->endpoint[ep];
                        printf("   EP=%02x TYPE=%u PACKET=%u INTERVAL=%u\n",
                               e->bEndpointAddress,e->bmAttributes&3,
                               e->wMaxPacketSize,e->bInterval);
                    }
                }
            }
            libusb_free_config_descriptor(c);
        }
    }
    libusb_free_device_list(devices,1);
    libusb_exit(ctx);
    if(!found)fprintf(stderr,"Device %04x:%04x not visible (no device requests issued)\n",vid,pid);
    return found?0:4;
}
