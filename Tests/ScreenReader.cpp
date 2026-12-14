#include "../Broadcast/Screen.h"
#include <cstdio>
#include <io.h>
#include <fcntl.h>
#include <windows.h>
#include <gdiplus.h>
#include <string>
#include <sstream>
#include <iostream>
using namespace Gdiplus;
using namespace std;
string display(string s){
    if(s.empty()) return "未显示";
    if(s=="-") return "要不起";
    string text;
    for(char c:s) text+=(c=='T'?"10":string(1,c))+" ";
    return text;
}
int show(const wchar_t* path){
    Bitmap file(path);
    if(file.GetLastStatus()!=Ok || file.GetHeight()==0 ||
       abs(double(file.GetWidth())/file.GetHeight()-1280.0/591)>0.04){
        cerr<<"请使用 19.5:9 横屏牌桌截图\n";return 1;
    }
    Bitmap target(1280,591,PixelFormat32bppARGB);
    { Graphics graphics(&target); graphics.DrawImage(&file,0,0,1280,591); }
    BitmapData pixels{};
    Rect box(0,0,1280,591);
    if(target.LockBits(&box,ImageLockModeRead,PixelFormat32bppARGB,&pixels)!=Ok) return 1;
    string result=rc_screen(static_cast<unsigned char*>(pixels.Scan0));
    target.UnlockBits(&pixels);
    if(result=="settlement"){cout<<"本局结算，暂停记牌\n";return 0;}
    if(result.empty() || result.find('?')!=string::npos){cout<<"识别不完整，请更换清晰截图\n";return 1;}
    istringstream stream(result);
    string fields[7];
    for(auto& f:fields) getline(stream,f,'|');
    if(fields[0]=="stake") cout<<"选择加倍中\n";
    cout<<"我的手牌  "<<display(fields[1])<<"\n";
    if(!fields[2].empty()) cout<<"我的动作  "<<display(fields[2])<<"\n";
    for(int i:{3,4}) cout<<(i==3?"下家  ":"上家  ")<<display(fields[i])<<"    余牌 "<<
        (fields[i+2].empty()?"未知":fields[i+2])<<"\n";
    return 0;
}
int wmain(int argc,wchar_t** argv){
    if(argc>1){
        SetConsoleOutputCP(CP_UTF8);
        GdiplusStartupInput input;
        ULONG_PTR token;
        if(GdiplusStartup(&token,&input,nullptr)!=Ok) return 1;
        int result=show(argv[1]);
        GdiplusShutdown(token);
        return result;
    }
    static unsigned char bgra[1280*591*4];
    _setmode(_fileno(stdin),_O_BINARY);
    if(fread(bgra,1,sizeof bgra,stdin)!=sizeof bgra) return 1;
    puts(rc_screen(bgra));
}
