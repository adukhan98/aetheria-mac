// 8 bars at 75 BPM. Frame-locked plucks, droplets and a low swell at totality.
#define LEN (768*48000/30)
#include "../Instruments.h"

static void click(int f, double pan) {
    for(int strike=0;strike<2;strike++){
        double filter=0;
        for(int i=0;i<2200;i++){
            double t=i/(double)RATE;
            double raw=noise();
            filter+=.38*(raw-filter);
            double h=sin(TAU*(1700+strike*930)*t)*.35+sin(TAU*884*t)*.31;
            double val=gate(t/.0008)*exp(-278*t)*(h+filter*.87);
            sound(f*RATE/30+strike*3480+i,val*(strike?.104:.20),pan);
        }
    }
}
static void ripple(double t0) {
    for(int j=0;j<19;j++) {
        double note=285+1540*pow(.5+.5*noise(),2);
        double start=t0+.012*j+.0016*j*j;
        for (int i=0;i<6800;i++) {
            double t=i/(double)RATE;
            double b=gate(t/.004)*exp(-38*t)*sin(TAU*t*note*(.84+2.3*t));
            sound((int)(start*RATE)+i,b*.049*(1-j/21.),.38-.052*j);
        }
    }
}
static void rustle(double start,double dur,double amp) {
    double h=0,b=0;
    for(int i=0;i<dur*RATE;i++){
        double t=i/(double)RATE, k=t/dur, g=gate(k/.5)*gate((1-k)/.5);
        double n=noise();
        b+=.052*(n-b); h+=.21*(n-h);
        double flap=.61+.24*sin(TAU*(5*t-.49*t*t))+.15*sin(TAU*13*t);
        sound(start*RATE+i,g*amp*(h-b)*flap,-.8+1.6*k);
    }
}
int main(void) {
    srand(1580);
    const int chords[][6]={
        {38,50,57,61,64,66},{37,52,57,59,61,64},
        {35,47,54,57,62,66},{31,50,55,59,62,69},
        {30,45,54,57,62,64},{33,45,52,57,59,62},
        {35,47,54,57,61,62},{38,45,54,57,62,64}
    };
    const int melody[][8]={
        {66,0,69,0,76,0,73,0},{71,0,0,76,0,73,0,69},
        {66,0,73,74,0,78,0,76},{74,0,71,0,69,0,0,62},
        {64,66,69,73,76,78,81,0},{76,0,0,0,0,0,0,0},
        {59,0,0,0,66,0,0,69},{66,0,64,0,62,0,0,0}
    };
    for(int b=0;b<8;b++){
        double time=b*3.2;
        pad(time-.71,chords[b][0],.087,5.1,.014);
        for(int i=1;i<6;i++){
            pad(time-.74+.07*i,chords[b][i],b==6?.053:.036,5.16,.70*noise());
            if(b!=5) tine(time+.19*(i-1)+.04,chords[b][i],.034,.46*noise(),0);
        }
        for(int i=0;i<8;i++) {
            if(melody[b][i]) tine(time+.08+.4*i+.013*noise(),melody[b][i],b==4?.083:.10,.3*noise(),0);
        }
        if(b<5) for(int j=0;j<6;j++)
            tine(time+1.18+.268*j,chords[b][j%4+2]+12,.016,.56*noise(),1);
    }
    double bells[][2]={{1.66,81},{2.73,85},{3.13,88},{4.46,81},{5.57,85},{6.43,86},{7.42,90},
                       {9.7,86},{10.97,81},{11.15,83},{12.96,86},{13.37,88},{14.13,93},
                       {15.24,97},{16.32,88},{19.23,71},{20.91,85},{21.58,86},{22.42,81},{23.97,74}};
    for(unsigned i=0;i<sizeof(bells)/sizeof(bells[0]);i++) tine(bells[i][0],bells[i][1],.030,.59*noise(),1);
    click(48,.4); click(132,.3); click(328,.24); click(387,-.26); click(488,.12);
    rustle(.06,1.55,.069); rustle(1.75,1.78,.095); rustle(4.43,1.52,.069);
    rustle(10.19,2.66,.071); ripple(328./30);
    bloom(2.97,2.5,.066); bloom(7.07,2.21,.049);
    bloom(10.96,1.22,.045); bloom(14.53,2.9,.061);
    bloom(19.21,5,.163); bloom(21.42,2.44,.067);
    master();
}
