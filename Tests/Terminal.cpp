#include "Bridge.h"
#include <iostream>
#include <string>
int main(int argc,char** argv){
    if(argc<3) return 1;
    std::string start=argv[1],seat=argv[2],history=argc>3?argv[3]:"";
    std::cout<<rc_analyze("Vendor/data/models/ts",start.c_str(),history.c_str(),
        seat.empty()?0:seat[0]-'0',seat.size()>1 && seat[1]=='1',7,10,
        seat.size()>2 && seat[2]=='4'?4:1,160,550)<<std::endl;
}
