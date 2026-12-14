#include "Rules.hpp"
#include "Bridge.h"
#include <iostream>
#include <cassert>
#include <thread>
#include <atomic>
#include <numeric>
using namespace coach;
H h(std::string s){return H::parse(s);}
namespace {
struct Label { int x,y; uint32_t rgb; std::string value; };
std::vector<Label> labels;
void capture(int x,int y,int w,int h,int size,uint32_t rgb,const char *text){
    assert(x>=0 && y>=0 && w>0 && h>0 && x+w<=RC_STRIP_WIDTH && y+h<=RC_STRIP_HEIGHT);
    if(text) labels.push_back({x,y,rgb,text});
}
bool shown(const std::string& value,int x,int row){
    return std::any_of(labels.begin(),labels.end(),[&](const auto& label){
        return label.value==value && label.x>=x && label.y==9+row*54;
    });
}
void checkStrip(){
    int32_t pool[]={2,3,2,1,3,3,3,3,1,4,3,2,1};
    int32_t counts[]={16,15,16};
    rc_strip(capture,pool,counts,1,2,"5","","");
    assert(shown("5",940,2) && shown("上",825,0));
    assert(labels[2*5+1].value=="4" && labels[2*5+1].rgb==0xFF6965);
    assert(labels[2*12+1].value=="2");
    labels.clear();
    rc_strip(capture,pool,counts,1,0,"5 9","K A J","");
    assert(shown("9",940,0) && shown("K",1200,0) && shown("A",1200,1) && shown("J",1200,2));
    labels.clear();
    rc_strip(capture,pool,counts,2,0,"TT - - JJ","-","");
    assert(shown("1010",940,0) && shown("JJ",940,0) && shown("过",1200,0));
    assert(!shown("2",1170,1) && !shown("3",1170,2));
    labels.clear();
    rc_strip(capture,pool,counts,1,2,"5","","");
    assert(!shown("9",940,0) && !shown("荐",1170,0));
    labels.clear();
    rc_strip(capture,nullptr,nullptr,0,-1,"","K A J","等待广播信号");
    assert(!shown("荐",1170,0) && labels.back().value=="等待广播信号");
    labels.clear();
    rc_strip(capture,pool,counts,0,0,"3456789TJQKA - - 2 - - 334455667788","334455667788","");
    assert(shown("887766554433",940,1));
}
}
int main(int argc,char** argv){
    checkStrip();
    if(argc>1 && std::string(argv[1])=="analyze"){
        if(argc<4) return 1;
        std::cout<<rc_analyze("RunCoach/Vendor/data/models/ts",argv[2],argv[3],argc>4?std::atoi(argv[4]):0,1,7,0,1,128,650)<<"\n";
        return 0;
    }
    Rules r;
    auto room=decodeRules(7,10,1);
    assert(allowed(h("34"),h("4"),{},false,false,room));
    assert(!allowed(h("34"),h("4"),{},false,true,room));
    assert(!allowed(h("33345"),h("3334"),{},false,false,room));
    assert(allowed(h("33345"),h("33345"),{},false,false,room));
    assert(allowed(h("333445"),h("33344"),{},false,false,room));
    assert(allowed(h("33344456"),h("33344456"),{},false,false,room));
    assert(!allowed(h("33344456"),h("333444"),{},false,false,room));
    assert(!allowed(h("3333456"),h("333345"),{},false,false,room));
    assert(shape(h("AAA"),decodeRules(7|2048,10,1)).type==MT_TRIPLE);
    assert(shape(h("3333456"),decodeRules(7|8192,10,1)).type==MT_BOMB);
    assert(shape(h("333345"),decodeRules(7|512,10,1)).type==FourTwo);
    assert(!allowed(h("33345"),h("33345"),{},false,false,decodeRules(7|64,10,1)));
    assert(moves(h("4"),h("3"),false,false,room).size()==1);
    assert(moves(h("4"),h("3"),false,false,decodeRules(7|4096,10,1)).size()==2);
    Table bombs;
    bombs.play(h("3333456"),room);
    assert(bombs.bombs[0]==0);
    bombs.play(h("AAA"),room);
    assert((score(Deal{},1,bombs,room)==std::array<int,3>{-10,20,-10}));
    room.multiplier=4;
    assert((score(Deal{},1,bombs,room)==std::array<int,3>{-10,20,-10}));
    assert(shape(h("4444567"),r).type==FourThree);
    assert(allowed(h("4444567"),h("4444567"),h("3333456"),false,false,r));
    assert(allowed(h("AAA"),h("AAA"),h("KKKK"),false,false,r));
    assert(!allowed(h("AAA"),h("AAA"),h("KKKK"),false,false,{false}));
    assert(!allowed(h("334K"),h("4"),{},true,false,r));
    assert(!allowed(h("34"),h("4"),{},false,true,r));
    assert(!allowed(h("4444"),h("4"),{},false,false,{true,false}));
    assert(allowed(h("4445"),h("4445"),h("33367"),false,false,r));
    assert(!allowed(h("44457"),h("4445"),h("33367"),false,false,r));
    assert(moves(h("3333"),h("2"),false,false,r).front()==h("3333"));
    assert(moves(h("AAA"),h("2"),false,false,r).front()==h("AAA"));
    assert(moves(h("K"),h("2"),false,false,r).front().empty());
    assert(Partition{r}.count(h("3333456"))==1);
    Deal ending{H{},h("4"),h("3333444455556666")};
    auto points=score(ending,0,{},r);
    assert(points[0]==32 && points[1]==0 && points[2]==-32);
    Rules doubled;
    doubled.multiplier=4;
    Deal round3{h("QQJ6665543"),H{},h("T99877")};
    assert((score(round3,1,{},doubled)==std::array<int,3>{-40,64,-24}));
    Deal round6{h("KQQJJT8876655433"),H{},h("KQQJJTT986655443")};
    assert((score(round6,1,{},doubled)==std::array<int,3>{-128,256,-128}));
    Table t; t.play(h("3"),r); t.play({},r); t.play({},r);
    assert(t.turn==0 && t.target.empty());
    std::string hand="334455667789TJQA";
    std::string dir="RunCoach/Vendor/data/models/ts";
    auto photo=std::string(rc_analyze(dir.c_str(),"AKJJJT9876665433","5",1,0,7,10,1,8,600));
    assert(photo.find("\"counts\":[16,15,16]")!=std::string::npos);
    assert(photo.find("\"pool\":[2,3,2,1,3,3,3,3,1,4,3,2,1]")!=std::string::npos);
    assert(photo.find("\"turn\":2")!=std::string::npos);
    auto freeLead=std::string(rc_analyze(dir.c_str(),"445566778899TJQA","",0,0,7,10,1,8,600));
    assert(freeLead.find("\"neural\":true")!=std::string::npos);
    assert(freeLead.find("\"move\":\"")!=std::string::npos);
    auto counter=std::string(rc_analyze(dir.c_str(),hand.c_str(),"",0,0,7|16384,10,1,8,600));
    assert(counter.find("\"options\":[]")!=std::string::npos);
    auto run=[&](std::string s){
        return std::string(rc_analyze(dir.c_str(),hand.c_str(),s.c_str(),0,1,7,0,1,32,600));
    };
    auto result=run("");
    std::cout<<result<<std::endl;
    assert(result.find("\"neural\":true")!=std::string::npos);
    assert(run("-").find("error")!=std::string::npos);
    assert(run("3 3333").find("error")!=std::string::npos);
    assert(run("3 4 5 -").find("error")!=std::string::npos);
    assert(run("3 4 5").find("error")==std::string::npos);
    std::cout<<"checks passed"<<std::endl;
    if(argc<2) return 0;
    int sets=std::atoi(argv[1]);
    std::atomic<int> next{},wins{},net{},fallback{},decisions{},baselineWins{},baselinePoints{};
    auto task=[&]{
        for(int k;(k=next++)<sets;){
            Rng rng(70001+k);
            auto deck=shuffledDeck(rng);
            Deal deal{};
            int first=-1;
            for(int j=0;j<48;j++){
                if(deck[j]==0 && first<0) first=j/16;
                deal[j/16].add(deck[j]);
            }
            for(int me=0;me<3;++me) for(int mode=0;mode<=1;++mode){
                auto d=deal;
                Table table{first,first,{},true};
                std::string history;
                for(int step=0;step<145;step++){
                    int i=table.turn;
                    auto options=moves(d[i],table.target,d[(i+1)%3].total()==1,table.opening,r);
                    assert(!options.empty());
                    H chosen=options.front();
                    // Baseline sheds the most cards, ties by lowest main rank.
                    for(auto m:options) if(m.total()>chosen.total() ||
                        (m.total()==chosen.total() && shape(m,r).rank<shape(chosen,r).rank)) chosen=m;
                    if(mode && me==i && options.size()>1){
                        decisions++;
                        std::string json=rc_analyze(dir.c_str(),deal[i].str().c_str(),history.c_str(),
                            (first+3-i)%3,1,7,0,1,8,1500);
                        auto pos=json.find("\"move\":\"");
                        if(pos!=json.npos){
                            pos+=8;
                            chosen=h(json.substr(pos,json.find('"',pos)-pos));
                        }else fallback++;
                    }
                    assert(std::find(options.begin(),options.end(),chosen)!=options.end());
                    history+=(chosen.empty()?"-":chosen.str())+" ";
                    table.play(chosen,r);
                    d[i].sub(chosen);
                    if(d[i].empty()){
                        auto p=score(d,i,table,r);
                        assert(p[0]+p[1]+p[2]==0);
                        if(mode){net+=p[me];wins+=int(i==me);}
                        else {baselinePoints+=p[me];baselineWins+=int(i==me);}
                        break;
                    }
                    assert(step!=144);
                }
            }
        }
    };
    std::vector<std::thread> workers;
    for(int i=0;i<4;++i) workers.emplace_back(task);
    for(auto& w:workers) w.join();
    std::cout<<"games "<<3*sets<<" wins "<<wins<<" net "<<net<<" baseline "<<baselineWins
        <<" net "<<baselinePoints<<" decisions "<<decisions<<" fallback "<<fallback<<std::endl;
}
