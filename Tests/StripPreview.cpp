#define NOMINMAX
#include <windows.h>
#include <gdiplus.h>
#include "Strip.h"
#include <array>
#include <string>
#include <algorithm>
#include <sstream>
#include <iostream>
using namespace Gdiplus;

namespace {
Graphics* canvas;
void paint(int x,int y,int w,int h,int size,uint32_t rgb,const char* text){
    SolidBrush brush(Color(0xff000000u|rgb));
    if(!text){
        if(!size){canvas->FillRectangle(&brush,x,y,w,h); return;}
        auto d=size*2;
        GraphicsPath path;
        path.AddArc(x,y,d,d,180,90);
        path.AddArc(x+w-d,y,d,d,270,90);
        path.AddArc(x+w-d,y+h-d,d,d,0,90);
        path.AddArc(x,y+h-d,d,d,90,90);
        path.CloseFigure();
        canvas->FillPath(&brush,&path);
        return;
    }
    wchar_t label[256]{};
    MultiByteToWideChar(CP_UTF8,0,text,-1,label,256);
    FontFamily family(L"Microsoft YaHei");
    Font original(&family,REAL(size),FontStyleBold,UnitPixel);
    StringFormat fmt(StringFormat::GenericTypographic());
    fmt.SetAlignment(StringAlignmentCenter);
    fmt.SetLineAlignment(StringAlignmentCenter);
    fmt.SetFormatFlags(StringFormatFlagsNoWrap);
    RectF bounds;
    canvas->MeasureString(label,-1,&original,PointF(0,0),&fmt,&bounds);
    REAL scale=std::min({1.f,w/std::max(1.f,bounds.Width),h/std::max(1.f,bounds.Height)});
    Font adjusted(&family,scale*size,FontStyleBold,UnitPixel);
    canvas->DrawString(label,-1,&adjusted,RectF(REAL(x),REAL(y),REAL(w),REAL(h)),&fmt,&brush);
}
int render(const wchar_t* output){
    // Input lines: pool, counts, first + turn, played cards, recommendations.
    std::array<int32_t,13> pool{};
    std::array<int32_t,3> counts{};
    int first,turn;
    for(auto& n:pool) if(!(std::cin>>n)) return 2;
    for(auto& n:counts) if(!(std::cin>>n)) return 2;
    if(!(std::cin>>first>>turn)) return 2;
    std::string plays,tips,unused;
    std::getline(std::cin,unused);
    std::getline(std::cin,plays);
    std::getline(std::cin,tips);
    Bitmap bitmap(RC_STRIP_WIDTH,RC_STRIP_HEIGHT,PixelFormat32bppARGB);
    {
        Graphics g(&bitmap);
        canvas=&g;
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
        rc_strip(paint,pool.data(),counts.data(),first,turn,plays.c_str(),tips.c_str(),"");
        canvas=nullptr;
    }
    CLSID png{0x557cf406,0x1a04,0x11d3,{0x9a,0x73,0x00,0x00,0xf8,0x1e,0xf3,0x2e}};
    return bitmap.Save(output,&png,nullptr)==Ok ? 0 : 3;
}
}
int wmain(int argc,wchar_t** argv){
    if(argc!=2) return 1;
    GdiplusStartupInput input;
    ULONG_PTR token;
    if(GdiplusStartup(&token,&input,nullptr)!=Ok) return 1;
    int code=render(argv[1]);
    GdiplusShutdown(token);
    return code;
}
