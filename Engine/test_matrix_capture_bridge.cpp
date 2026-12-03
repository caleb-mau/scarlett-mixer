#include "MatrixCaptureBridge.hpp"
#include <cstdlib>
#include <iostream>
using namespace scarlett::audio;
static void check(bool ok) { if (!ok) std::abort(); }
int main() {
    MatrixEngine engine;
    MatrixCaptureBridge<5> bridge;
    std::array<Input,N> inputs{};
    std::array<Output,M> outputs{};
    float micL[4]{.75f,.75f,.75f,.75f}, micR[4]{-.75f,-.75f,-.75f,-.75f};
    float gameL[4]{.5f,.5f,.5f,.5f}, gameR[4]{-.5f,-.5f,-.5f,-.5f};
    float l[4]{}, r[4]{}, monitorL[4]{}, monitorR[4]{};
    inputs[id(Source::Mic)]={micL,micR};
    inputs[id(Source::Game)]={gameL,gameR};
    outputs[id(Bus::Monitor)]={monitorL,monitorR};
    check(engine.queue({Command::Kind::Send,static_cast<uint8_t>(id(Source::Game)),
                        static_cast<uint8_t>(id(Bus::Broadcast)),1.f}));
    check(bridge.render(engine,inputs,outputs,4));
    auto& t=bridge.transport();
    check(t.broadcast.consume(l,r,4)==4);
    for(int i=0;i<4;++i) check(l[i]==1.f && r[i]==-1.f && monitorL[i]==.5f && monitorR[i]==-.5f);
    check(engine.queue({Command::Kind::BusMute,0,static_cast<uint8_t>(id(Bus::Broadcast)),1.f}));
    check(bridge.render(engine,inputs,outputs,4));
    check(t.broadcast.consume(l,r,4)==4);
    for(int i=0;i<4;++i) check(l[i]==0 && r[i]==0);
    check(t.chatMic.dropped()==4 && t.broadcast.dropped()==0);
    check(t.chatMic.consume(l,r,4)==4);
    for(int i=0;i<4;++i) check(l[i]==.75f && r[i]==-.75f);
    check(!bridge.render(engine,inputs,outputs,8193));
    outputs[id(Bus::Monitor)].r=nullptr;
    check(!bridge.render(engine,inputs,outputs,4));
    check(t.broadcast.consume(l,r,4)==0 && t.chatMic.consume(l,r,4)==0);
    for(int i=0;i<4;++i) check(l[i]==0 && r[i]==0);
    outputs[id(Bus::Monitor)].r=monitorR;
    check(bridge.render(engine,inputs,outputs,4));
    check(bridge.render(engine,inputs,outputs,4));
    bridge.resetQuiescent();
    check(t.broadcast.dropped()==0 && t.chatMic.dropped()==0);
    check(t.broadcast.consume(l,r,4)==0 && t.chatMic.consume(l,r,4)==0);
    micL[0]=.25f; micR[0]=-.25f;
    check(bridge.render(engine,inputs,outputs,4));
    check(t.chatMic.consume(l,r,4)==4 && l[0]==.25f && r[0]==-.25f);
    check(t.broadcast.consume(l,r,4)==4 && l[0]==0 && r[0]==0);
    std::cout<<"MATRIX_CAPTURE_BRIDGE_OK\n";
}
