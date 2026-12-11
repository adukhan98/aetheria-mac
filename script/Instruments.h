#pragma once
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#define RATE 48000
#ifndef LEN
#define LEN (32*RATE)
#endif
#define TAU 6.283185307179586
static double track[LEN][2], wet[LEN][2];
static double noise(void) { return rand()/(double)RAND_MAX*2-1; }
static double pitch(double n) { return 440*pow(2,(n-69)/12); }
static double gate(double t) { return t<0?0:t>1?1:t*t*(3-2*t); }
static void sound(int i,double x,double pan) {
    if (i<0||i>=LEN) return;
    track[i][0]+=x*sqrt(.5-.5*pan); track[i][1]+=x*sqrt(.5+.5*pan);
}
static void tine(double start,double key,double amp,double pan,int bell) {
    const double partials[]={1,2.001,3.004,4.013,5.028,6.05,7.076};
    const double pluck[]={1,.41,.18,.095,.043,.052,.021};
    const double crystal[]={1,.08,.015,.18,.07,.012,.031};
    double f=pitch(key);
    for (int h=0; h<7; h++) {
        double hz=f*partials[h]*(1+(bell&&h>=3?.043:0));
        if (hz>13300) continue;
        double a=amp*(bell?crystal:pluck)[h];
        double phase=0,ratio=(bell?.64:1.04)*(1+h*.72)*sqrt(f/440);
        double d=exp(-ratio/RATE);
        for (int j=0; j<8*RATE && start*RATE+j<LEN; j++) {
            double t=j/(double)RATE;
            double env=gate(t*190)*a;
            phase+=TAU*hz/RATE;
            sound((int)(start*RATE)+j,env*(sin(phase)+.36*sin(phase*1.00195)),pan);
            a*=d;
            if(a<.000012) break;
        }
    }
}
static void pad(double start,double key,double amp,double duration,double pan) {
    double f=pitch(key),phase=TAU*noise();
    for(int j=0; j<duration*RATE; j++){
        double t=j/(double)RATE;
        double a=amp*gate(t/1.38)*gate((duration-t)/2.1);
        double p=TAU*f*t+phase;
        double x=sin(p)+.47*sin(.997*p+1.3)+.41*sin(1.0021*p+.4)+.18*sin(2*p+.7)+.064*sin(3*p+1.1);
        sound((int)(start*RATE)+j,x*a,pan);
    }
}
static void bloom(double peak, double duration,double volume) {
    double lo=0,hi=0,s=0;
    for(int j=0;j<duration*RATE;j++){
        double t=j/(double)RATE,k=t/duration,r=noise();
        double env=gate(k/.66)*gate((1-k)/.34);
        lo+=.019*(r-lo); hi+=(.023+.16*k*k)*(r-hi);
        s+=TAU*(52+34*exp(-7*fabs(k-.66)))/RATE;
        double tone=sin(s)*gate((k-.55)/.12)*gate((1-k)/.22);
        sound((int)((peak-.66*duration)*RATE)+j,volume*env*((hi-lo)*1.3+tone*.86),.6*sin(k*TAU));
    }
}
static void master(void) {
    // Diffuse stereo tail and cross-fed dotted eighth echoes.
    for(int i=0;i<LEN;i++) for(int c=0;c<2;c++) {
        if(i>28800) track[i][c]+=.195*track[i-28800][1-c];
    }
    static double buf[LEN];
    for(int c=0;c<2;c++) {
        int delays[]={1901,2411,2711,3253,3761,4073,4649,5153};
        for(int n=0;n<8;n++){
            int delay=delays[n]+c*(n+7)*9;
            double filter=0;
            for(int i=0;i<LEN;i++){
                double y=i>=delay?buf[i-delay]:0;
                filter+=.33*(y-filter);
                buf[i]=.74*track[i][c]+.26*track[i][1-c]+.833*filter;
                wet[i][c]+=y*.093;
            }
        }
        for (int stage=0;stage<4;stage++) {
            int delay=(int[]){739,523,331,173}[stage]+c*12;
            for(int i=0;i<LEN;i++){
                double z=i<delay?0:buf[i-delay];
                buf[i]=wet[i][c]+.65*z;
                wet[i][c]=z-.65*buf[i];
            }
        }
    }
    for(int i=0;i<LEN;i++) {
        double fade=gate(i/(.25*RATE))*gate((LEN-i)/(2.36*RATE));
        for(int c=0;c<2;c++){
            float x=.93*fade*tanh(1.47*(track[i][c]+wet[i][c]));
            fwrite(&x,4,1,stdout);
        }
    }
}
