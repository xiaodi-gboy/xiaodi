#include "Bridge.h"
#include "Rules.hpp"
#include "paodekuai/policy.h"
#include <sstream>
#include <chrono>
#include <cmath>

namespace coach {
using Clock=std::chrono::steady_clock;
inline void require(bool ok,const char* msg){if(!ok) throw std::runtime_error(msg);}
H read(std::string s){
    if(s=="-") return {};
    require(!s.empty() && s.size()<=16 && s.find_first_not_of("3456789TJQKA2")==s.npos,"点数格式有误");
    return H::parse(s);
}
struct Check {int seat; H played, target, action; bool guard;};
struct Game {
    Table t;
    Rules rules;
    PublicView view;
    H pool=H::parse("3333444455556666777788889999TTTTJJJJQQQQKKKKAAA2");
    std::vector<Check> checks;
    Deal out{};
    int winner=-1;
    Game(std::string start,std::string actions,int first,bool opening,Rules rules):rules(rules){
        require(first>=0 && first<3,"先手错误");
        t.turn=t.leader=first; t.opening=opening;
        view.requireOpeningThree=opening;
        view.myHand=read(start);
        view.cardCounts.fill(16);
        require(view.myHand.total()==16 && pool.contains(view.myHand),"初始手牌应为合法的16张");
        pool.sub(view.myHand);
        require(!opening || (first==0 ? view.myHand.c[0]>0 : pool.c[0]>0),"开门见三要求先手持有 3");
        std::istringstream ss(actions);
        std::string token;
        while(ss>>token){
            int i=t.turn;
            require(winner<0,"本局已结束");
            H m=read(token);
            bool guard=view.cardCounts[(i+1)%3]==1;
            bool last=m.total()==view.cardCounts[i];
            require(view.cardCounts[i]>=m.total(),"余牌数不足");
            if(!i){
                auto legal=moves(view.myHand,t.target,guard,t.opening,rules);
                require(std::find(legal.begin(),legal.end(),m)!=legal.end(),"我的出牌或过牌不合法");
                view.myHand.sub(m);
            }else{
                require(pool.contains(m),"牌面重复或超出牌库");
                if(m.empty()) require(!t.target.empty(),"首出不能过");
                else {
                    H possible=m;
                    if(!last) possible.add(12);
                    auto r=rules; r.split=true;
                    require(allowed(possible,m,t.target,false,t.opening,r),"对手出牌与规则不符");
                }
                if((m.empty() && !rules.mayPass) || (!m.empty() && (guard || !rules.split)))
                    checks.push_back({i,out[i],t.target,m,guard});
                pool.sub(m);
            }
            out[i].add(m);
            view.history.push_back({i,m});
            view.lastMove[i]=m;
            view.cardCounts[i]-=m.total();
            t.play(m,rules);
            if(last) winner=i;
        }
        view.activePlayerId=t.turn;
        view.lastPlayerId=t.leader;
        view.toBeat=t.target;
        for(int n:t.bombs) view.bombCount+=n;
    }
    bool sample(Deal& d,Rng& rng) const {
        d={view.myHand,{},pool};
        for(int n=0;n<view.cardCounts[1];n++){
            int pick=rng.below(d[2].total()), k=0;
            while(pick>=d[2].c[k]) pick-=d[2].c[k++];
            d[1].add(k); d[2].add(k,-1);
        }
        for(auto& c:checks){
            H hand=d[c.seat]; hand.add(out[c.seat]); hand.sub(c.played);
            if(c.action.empty()){
                if(!moves(hand,c.target,c.guard,false,rules).front().empty()) return false;
            }else if(!allowed(hand,c.action,c.target,c.guard,false,rules)) return false;
        }
        return true;
    }
};
inline double priority(H hand,H m,Rules r){
    if(m==hand) return 1000;
    if(m.empty()) return 0;
    auto a=shape(m,r);
    double value=m.total()*4-a.rank*0.35;
    if(a.type==MT_BOMB) value-=18;
    for(int i=0;i<13;++i) if(m.c[i] && m.c[i]<hand.c[i])
        value-=bombAt(i,hand.c[i],r)?14:2;
    return value;
}
struct Result {int win; std::array<int,3> points;};
Result simulate(Deal d,Table t,Rules r,H action,int depth=0){
    for(int step=0;step<145;++step){
        int i=t.turn;
        if(step){
            auto legal=moves(d[i],t.target,d[(i+1)%3].total()==1,t.opening,r);
            require(!legal.empty(),"规则冲突");
            if(depth>0 && legal.size()>1){
                Result best{}; int bestScore=-100000;
                for(H m:legal){
                    auto child=simulate(d,t,r,m,depth-1);
                    if(child.points[i]>bestScore){bestScore=child.points[i];best=child;}
                }
                return best;
            }
            action=*std::max_element(legal.begin(),legal.end(),[&](H a,H b){
                return priority(d[i],a,r)<priority(d[i],b,r);
            });
        }
        t.play(action,r);
        d[i].sub(action);
        if(d[i].empty()) return {i,score(d,i,t,r)};
    }
    throw std::runtime_error("牌局未收敛");
}
struct Option {H move; double rank=0,points=0; int wins=0,steps=0;};

std::string analyze(Game& g,std::string dir,int limit,int ms,bool advise){
    auto until=Clock::now()+std::chrono::milliseconds(ms);
    auto& v=g.view;
    auto& t=g.t;
    auto r=g.rules;
    std::vector<Option> opts;
    bool neural=false;
    if(advise && t.turn==0 && g.winner<0){
        std::unordered_map<uint64_t,double> preferences;
        if(!dir.empty()){
            static thread_local Policy policy;
            static thread_local std::string loaded;
            if(loaded==dir || policy.Load(dir)){
                loaded=dir;
                auto decision=policy.Decide(v);
                for(size_t i=0;i<decision.options.size();i++)
                    preferences[decision.options[i].key()]=decision.probs[i];
                neural=true;
            }
        }
        Partition p{r,{}};
        for(auto m:moves(v.myHand,t.target,v.cardCounts[1]==1,t.opening,r)){
            H remain=v.myHand; remain.sub(m);
            int steps=p.count(remain);
            opts.push_back({m,priority(v.myHand,m,r)+35*preferences[m.key()]-9*steps,0,0,steps});
        }
        std::stable_sort(opts.begin(),opts.end(),[](auto a,auto b){return a.rank>b.rank;});
        if(opts.size()>6) opts.resize(6);
        require(!opts.empty(),"没有合法候选");
    }
    Rng rng(v.myHand.key()+g.pool.key()+v.history.size());
    int n=0;
    int bombs[3]{}, aces[3]{}, ranks[3][13]{};
    if(opts.empty()) limit=std::min(24,limit);
    for(int k=0;k<limit*80 && n<limit && g.winner<0;k++){
        if(k && Clock::now()>until && (n || k>=100)) break;
        Deal d;
        if(!g.sample(d,rng)) continue;
        ++n;
        for(int i:{1,2}){
            bombs[i]+=hasBomb(d[i],r);
            aces[i]+=r.aceBomb && d[i].c[11]==3;
            for(int j=0;j<13;j++) ranks[i][j]+=d[i].c[j]>0;
        }
        for(auto& opt:opts){
            auto outcome=simulate(d,t,r,opt.move,g.pool.total()+v.myHand.total()<=9?5:0);
            opt.points+=outcome.points[0];
            opt.wins+=outcome.win==0;
        }
    }
    require(n || g.winner>=0,"未找到符合记录的分牌，请核对出牌");
    if(n>=8) std::stable_sort(opts.begin(),opts.end(),[](auto a,auto b){
        if(a.steps==0 || b.steps==0) return a.steps<b.steps;
        return a.points>b.points;
    });
    std::ostringstream out;
    out<<"{\"neural\":"<<(neural?"true":"false")<<",\"turn\":"<<t.turn
       <<",\"winner\":"<<g.winner<<",\"hand\":\""<<v.myHand.str()<<"\",\"counts\":["
       <<v.cardCounts[0]<<","<<v.cardCounts[1]<<","<<v.cardCounts[2]<<"],\"pool\":[";
    for(int i=0;i<13;i++) out<<(i?",":"")<<int(g.pool.c[i]);
    out<<"],\"samples\":"<<n<<",\"risks\":[";
    for(int i:{1,2}){
        out<<(i==1?"":",")<<"["<<bombs[i]<<","<<aces[i];
        for(int j:ranks[i]) out<<","<<j;
        out<<"]";
    }
    out<<"],\"options\":[";
    for(auto& o:opts){
        out<<(&o==&opts.front()?"":",")<<"{\"move\":\""<<o.move.str()
           <<"\",\"wins\":"<<o.wins<<",\"net\":"<<o.points/n<<",\"remaining\":"<<o.steps<<"}";
    }
    return out.str()+"]}";
}
}
extern "C" const char* rc_analyze(const char* dir,const char* hand,const char* events,
        int first,int opening,int flags,int bombPay,int multiplier,int limit,int ms){
    static thread_local std::string result;
    try{
        auto rules=coach::decodeRules(flags,bombPay,multiplier);
        coach::Game game(hand?hand:"",events?events:"",first,opening,rules);
        result=coach::analyze(game,dir?dir:"",std::clamp(limit,1,2000),std::clamp(ms,10,3000),!(flags&16384));
    }catch(const std::runtime_error& e){
        result=std::string("{\"error\":\"")+e.what()+"\"}";
    }catch(...){result="{\"error\":\"分析失败\"}";}
    return result.c_str();
}
