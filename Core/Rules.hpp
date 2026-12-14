#pragma once
#include "paodekuai/moves.h"
#include "paodekuai/public_view.h"
#include <algorithm>
#include <stdexcept>
#include <unordered_map>
namespace coach {
using namespace paodekuai;
using H=CardSet;
using Deal=std::array<H,3>;
struct Rules {
    bool aceHigh=true, split=true, shortFinish=true;
    int bombPay=0, multiplier=1;
    bool triples=false, tripleOne=false, tripleTwo=true, pairOnly=false;
    bool barePlane=false, wings=true, fourTwo=false, fourThree=true;
    bool aceBomb=true, mayPass=false, fourThreeBomb=false;
};
inline Rules decodeRules(int f,int pay,int multiplier){
    Rules r{bool(f&1),bool(f&2),bool(f&4),std::clamp(pay,0,100),std::clamp(multiplier,1,16)};
    // Keep flags 0...7 compatible with the original bridge.
    r.triples=f&8; r.tripleOne=f&16; r.tripleTwo=!(f&32); r.pairOnly=f&64;
    r.barePlane=f&128; r.wings=!(f&256); r.fourTwo=f&512; r.fourThree=!(f&1024);
    r.aceBomb=!(f&2048); r.mayPass=f&4096; r.fourThreeBomb=f&8192;
    return r;
}
inline bool bombAt(int i,int n,Rules r){ return n==4 || (r.aceBomb && i==11 && n==3); }
inline bool hasBomb(H h,Rules r){
    for(int i=0;i<13;++i) if(bombAt(i,h.c[i],r)) return true;
    return false;
}
inline int high(H h){
    for(int i=12;i>=0;--i) if(h.c[i]) return i;
    return -1;
}
constexpr int FourThree=20, TripleOne=21, FourTwo=22;
inline MoveInfo shape(H m,Rules r){
    int n=m.total();
    if(n==3 && r.aceBomb && m.c[11]==3) return {MT_BOMB,r.aceHigh?11:-1,1};
    if(n==7 && r.fourThree) for(int i=0;i<11;i++) if(m.c[i]==4) return {r.fourThreeBomb?MT_BOMB:FourThree,i,1};
    if(n==6 && r.fourTwo) for(int i=0;i<11;i++) if(m.c[i]==4) return {FourTwo,i,1};
    if(n==4) for(int i=0;i<12;i++) if(m.c[i]==3) return {TripleOne,i,1};
    return detectMove(m);
}
inline bool allowed(H h,H m,H target,bool guard,bool opening,Rules r){
    if(m.empty() || !h.contains(m) || (opening && !m.c[0])) return false;
    auto a=shape(m,r);
    if(a.type==MT_WRONG) return false;
    if(!r.split) for(int i=0;i<13;i++)
        if(bombAt(i,h.c[i],r) && m.c[i] && m.c[i]!=h.c[i]) return false;
    if(a.type==MT_SINGLE && guard && a.rank!=high(h)) return false;
    if(a.type==MT_TRIPLE_TWO && (!r.tripleTwo ||
        (r.pairOnly && std::find(m.c.begin(),m.c.end(),2)==m.c.end()))) return false;
    if((a.type==MT_PLANE_SOLO || a.type==MT_PLANE_PAIR) && !r.wings) return false;
    bool tail=h==m && r.shortFinish;
    if(a.type==MT_TRIPLE && !r.triples && !tail) return false;
    if(a.type==TripleOne && !r.tripleOne && !tail) return false;
    if(a.type==MT_TRIPLE_STRAIGHT && !r.barePlane && !tail) return false;
    if(target.empty()) return true;
    auto b=shape(target,r);
    if(a.type==MT_BOMB) return b.type!=MT_BOMB || a.rank>b.rank;
    if(tail && (a.type==MT_TRIPLE || a.type==TripleOne) && b.type==MT_TRIPLE_TWO) return a.rank>b.rank;
    return a.type==b.type && a.len==b.len && a.rank>b.rank;
}
inline std::vector<H> moves(H h,H target,bool guard,bool opening,Rules rules){
    auto all=genAllMoves(h);
    if(rules.tripleOne || (rules.shortFinish && h.total()==4)){
        for(int q=0;q<12;++q) if(h.c[q]>=3)
            for(int j=0;j<13;++j) if(j!=q && h.c[j]){
                H m; m.add(q,3); m.add(j); all.push_back(m);
            }
    }
    if(h.total()>=6 && (rules.fourTwo || rules.fourThree)){
        for(int q=0;q<11;++q) if(h.c[q]==4){
            H m; m.add(q,4);
            auto wings=[&](auto&& self,int start,int left)->void {
                if(!left){all.push_back(m);return;}
                for(int i=start;i<13;++i) if(m.c[i]<h.c[i]){
                    m.add(i); self(self,i,left-1); m.add(i,-1);
                }
            };
            if(rules.fourTwo && (target.empty() || target.total()==6)) wings(wings,0,2);
            if(rules.fourThree && (rules.fourThreeBomb || target.empty() || target.total()==7)) wings(wings,0,3);
        }
    }
    std::erase_if(all,[&](H m){return !allowed(h,m,target,guard,opening,rules);});
    if((all.empty() || rules.mayPass) && !target.empty()) all.emplace_back();
    return all;
}
struct Table {
    int turn=0,leader=0;
    H target;
    bool opening=false;
    std::array<int,3> bombs{};
    void play(H m,Rules r){
        if(!m.empty()){
            leader=turn; target=m;
            if(shape(m,r).type==MT_BOMB) ++bombs[turn];
        }
        opening=false;
        turn=(turn+1)%3;
        if(turn==leader) target.clear();
    }
};
inline std::array<int,3> score(const Deal& h,int winner,const Table& t,Rules r){
    std::array<int,3> points{};
    for(int i=0;i<3;++i){
        int n=h[i].total();
        int loss=(n<=1?0:n==16?32:n)*r.multiplier;
        points[i]-=loss; points[winner]+=loss;
        for(int j=0;j<3;++j){
            int delta=t.bombs[i]*r.bombPay;
            points[j]-=delta; points[i]+=delta;
        }
    }
    return points;
}
struct Partition {
    Rules rules;
    std::unordered_map<uint64_t,int> memo;
    int count(H h){
        if(h.empty()) return 0;
        auto key=h.key();
        if(auto it=memo.find(key);it!=memo.end()) return it->second;
        int best=h.total();
        // Search all possible first plays so that short triples only occur last.
        auto list=moves(h,{},false,false,rules);
        std::sort(list.begin(),list.end(),[](H a,H b){return a.total()>b.total();});
        for(auto m:list){
            if(m==h) return memo[key]=1;
            H rest=h; rest.sub(m);
            best=std::min(best,1+count(rest));
            if(best==2) break;
        }
        return memo[key]=best;
    }
};
}
