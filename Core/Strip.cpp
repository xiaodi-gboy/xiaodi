#include "Strip.h"
#include <algorithm>
#include <array>
#include <sstream>
#include <string>
#include <vector>

namespace {
using namespace std;
constexpr uint32_t ink=0x101315, paper=0xF6F6F2, muted=0x90969E;
constexpr uint32_t mint=0x69F4CC, coral=0xFF6965, dim=0x575E66;
const string order="2AKQJT9876543";

string display(string move){
    if(move.empty() || move=="-") return "过";
    sort(move.begin(),move.end(),[](char a,char b){return order.find(a)<order.find(b);});
    string result;
    for(char c:move) result+=c=='T'?"10":string(1,c);
    return result;
}

vector<string> split(const char *s){
    istringstream input(s?s:"");
    vector<string> result;
    for(string token;input>>token;) result.push_back(display(token));
    return result;
}
}

extern "C" void rc_strip(RCPaint paint,const int32_t *pool,const int32_t *counts,
                         int first,int turn,const char *plays,const char *suggestions,const char *status){
    if(!paint) return;
    auto fill=[&](int x,int y,int w,int h,int radius,uint32_t rgb){
        paint(x,y,w,h,radius,rgb,nullptr);
    };
    auto text=[&](int x,int y,int w,int h,int size,uint32_t color,const string& s){
        paint(x,y,w,h,size,color,s.c_str());
    };
    fill(0,0,RC_STRIP_WIDTH,RC_STRIP_HEIGHT,0,ink);
    for(int i=0;i<15;i++){
        int x=16+52*i;
        bool joker=i<2;
        string label=joker?(i==0?"大":"小"):display(order.substr(i-2,1));
        if(!joker) fill(x,14,48,67,8,paper);
        text(x+1,14,46,67,i==7?38:46,joker?muted:ink,label);
        int n=joker?0:(pool?pool[14-i]:-1);
        text(x,85,48,78,53,n<=0?dim:(n==4?coral:paper),n<0?"·":to_string(n));
    }
    fill(810,14,2,148,0,0x40464A);
    const auto tips=split(suggestions);
    const bool show=turn==0 && !tips.empty() && counts;
    const int end=show?1166:1520;
    array<vector<string>,3> rows;
    if(counts && first>=0 && first<=2){
        int seat=first;
        for(auto& play:split(plays)){
            rows[seat].push_back(play);
            seat=(seat+1)%3;
        }
    }
    const char* labels[]={"我","下","上"};
    for(int row=0;row<3;++row){
        int i=(row+2)%3, y=9+54*row;
        bool active=counts && turn==i;
        fill(824,y, end-824,50,6,active?0x1C3733:0x1C2024);
        text(830,y,44,50,35,active?mint:muted,labels[i]);
        if(!counts) continue;
        text(878,y,49,50,36,counts[i]<=2?coral:(active?mint:paper),to_string(counts[i]));
        fill(932,y+8,2,34,0,0x41494D);
        const auto& moves=rows[i];
        // Keep the newest action legible. Drop older groups as the space fills.
        int capacity=end-950;
        vector<int> widths;
        for(auto it=moves.rbegin();it!=moves.rend();++it){
            int normal=*it=="过"?48:max(46,int(it->size())*24+12);
            if(!widths.empty() && normal>capacity) break;
            widths.push_back(min(capacity,normal));
            capacity-=normal+12;
            if(capacity<=0) break;
        }
        int x=944;
        for(size_t j=widths.size();j>0;--j){
            const auto& m=moves[moves.size()-j];
            text(x,y,widths[j-1],50,37,m=="过"?muted:(j==1?paper:0xABB4BC),m);
            x+=widths[j-1]+12;
        }
    }
    if(status && *status){
        fill(944,11,570,154,6,0x1C2024);
        text(953,12,552,152,40,muted,status);
    }else if(show){
        const int n=min(3,int(tips.size()));
        for(int k=0;k<n;k++){
            int height=n==1?158:50;
            int y=9+k*54;
            fill(1176,y,344,height,7,k==0?mint:0x283034);
            text(1184,y,50,height,31,k==0?ink:muted,k==0?"荐":to_string(k+1));
            text(1240,y,270,height,n==1?58:39,k==0?ink:paper,tips[k]);
        }
    }
}
