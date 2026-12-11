#include <metal_stdlib>
using namespace metal;

constant float2 size = float2(1536,1024);
constant float2 moon = float2(942,302);
constant float shore = 661;
constant float pi = 3.14159265359f;
constexpr sampler linearEdge(coord::normalized, filter::linear, address::clamp_to_edge);
constexpr sampler repeatNoise(coord::normalized, filter::linear, address::repeat);

struct Frame {
    float4 view;         // art coordinates of the viewport
    float4 clock;        // seconds, occultation, moon proximity, festival
    float4 pointer;      // pointer and previous location
    float4 touch;        // wake, drop strength, drop center
    float4 lamp;         // lantern light, wind, recent motion, time step
    float4 sun;          // day, golden hour, dawn, reserved
};
struct Vertex { float4 pos [[position]]; float2 uv; };
vertex Vertex screen(uint i [[vertex_id]]) {
    float2 q = float2((i << 1) & 2, i & 2);
    return { float4(q * float2(2,-2) + float2(-1,1),0,1), q };
}

float square(float a) { return a*a; }
float saturateExp(float x) { return exp2(-1.442695f*x); }
float hash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031f);
    q += dot(q, q.yzx+33.33f);
    return fract((q.x+q.y)*q.z);
}
float noise(texture2d<float> tex, float2 x) {
    float2 f = fract(x);
    return tex.sample(repeatNoise,(floor(x)+f*f*(3-2*f)+0.5f)/256.f).r;
}
float bank(float x) { return mix(693.f,686.f,smoothstep(15.f,608.f,x)) - 25.f*smoothstep(608.f,614.f,x); }

// Two time levels of the damped 2D wave equation, stored as height and velocity.
// Water space is foreshortened in the vertical direction.
kernel void wave(texture2d<half,access::read> prev [[texture(0)]],
                 texture2d<half,access::write> next [[texture(1)]],
                 constant Frame &u [[buffer(0)]], uint2 xy [[thread_position_in_grid]]) {
    uint2 dims = uint2(prev.get_width(),prev.get_height());
    if (any(xy >= dims)) return;
    float2 a = u.pointer.xy, b = u.pointer.zw;
    float2 p = (float2(xy)+.5f) * float2(2,1) + float2(0,shore);
    float2 edge = min(float2(xy),float2(dims - xy - 1));
    float absorb = smoothstep(0.f,14.f,min(edge.x,edge.y));
    float2 hv = float2(prev.read(xy).xy);
    float n = float(prev.read(xy + uint2(1,0)).r) + float(prev.read(xy-uint2(1,0)).r)
            + float(prev.read(xy + uint2(0,1)).r) + float(prev.read(xy-uint2(0,1)).r);
    float v = (hv.y + 0.45f * (n - hv.x*4.f)) * (.86f + .118f*absorb);
    if (u.touch.x > 0) {
        float2 ab = (b-a)*float2(1,2), ap = (p-a)*float2(1,2);
        float2 d = ap-ab*saturate(dot(ap,ab)/max(0.1f,dot(ab,ab)));
        float r = dot(d,d)/109.f;
        v += (1.f-r)*exp(-r)*u.touch.x;
    }
    if (u.touch.y > 0) {
        float2 d = (p-u.touch.zw)*float2(1,2);
        float r = dot(d,d)/152.f;
        v += (1.f-r)*exp(-r)*u.touch.y;
    }
    float damping = smoothstep(0.f,6.f,p.y-bank(p.x))*(0.8f+0.2f*absorb);
    next.write(half4(half((hv.x+v)*damping),half(v*damping),0,1),xy);
}

float3 paint(texture2d<float> tex, float2 p) {
    float2 q = p/size;
    float3 base = tex.sample(linearEdge,q).rgb;
    float2 k = .84f/size;
    float3 a = tex.sample(linearEdge,q+float2(k.x,k.y)).rgb + tex.sample(linearEdge,q-k).rgb;
    float3 b = tex.sample(linearEdge,q+float2(-k.x,k.y)).rgb + tex.sample(linearEdge,q+float2(k.x,-k.y)).rgb;
    return max(0.f, base + .16f*(base-.25f*(a+b)));
}
float3 fire(float x) {
    return float3(1,.135f,.022f)*x + float3(1,.65f,.19f)*square(x)*.47f + float3(.25f,.4f,.9f)*pow(max(x,0.f),4.f)*.065f;
}

// The silhouette follows an arc until totality. Coronal streamers are sampled
// in polar space so they remain attached to the moving arc of light.
float3 occult(float3 c, float2 p, float t, float e, texture2d<float> field) {
    float2 d = p-moon;
    float r = length(d);
    float2 axis = d / max(.01f,r);
    float2 a = d + float2(286.f,-65.f)*(1-e);
    float dist = length(a) - 141.f;
    float total = smoothstep(.78f,1.f,e);
    float eclipse = (1-smoothstep(-1.f,.5f,dist))*smoothstep(0.f,.065f,e);
    float3 dark = float3(.008f,.009f,.035f)+float3(.025f,.012f,.03f)*saturate(r/141.f);
    float outside = max(0.f, r-141.f);
    float ray = noise(field, axis*12 + t*.21f);
    ray += .43f*noise(field,axis*43 - float2(t*.65f,outside*.04f))+.18f*noise(field,axis*172+t*.23f);
    float n = noise(field,axis*17+float2(t*.37f, outside*.065f-t*.43f));
    n += .44f*noise(field,axis*72+float2(outside*.25f,t*.61f));
    float prominence = exp(-outside/(2.0f+square(n)*7.f))*(ray*.62f+.22f);
    float corona = .39f*exp(-outside/51.f)*square(ray) + exp(-outside/106.f)*.085f + prominence;
    float rim = exp(-abs(r-141.5f)*.46f);
    float jewel = exp(-length(d-float2(99.f,101.f))*.039f);
    float behind = (1-smoothstep(140.f,147.f,r));
    float3 sky = mix(c,dark,behind*total);
    sky = mix(sky,dark, eclipse*(1-smoothstep(141.f,151.f,r)));
    float k = (corona*smoothstep(140.f,143.f,r) + 1.53f*rim + .2f*exp(-abs(r-141.f)*.038f));
    k += jewel*(.8f+.13f*sin(t*1.8f));
    return sky + fire(k)*total;
}

fragment float4 landscape(Vertex in [[stage_in]], constant Frame &u [[buffer(0)]],
                          texture2d<float> lake [[texture(0)]], texture2d<float> field [[texture(1)]],
                          texture2d<float> waves [[texture(2)]], texture2d<float> reflection [[texture(3)]],
                          texture2d<float> day [[texture(4)]], texture2d<float> dusk [[texture(5)]]) {
    float2 p = u.view.xy + u.view.zw*in.uv;
    float t = u.clock.x, e = u.clock.y;
    float night = smoothstep(0.f,1.f,e);
    float mask = smoothstep(0.f,5.f,p.y-bank(p.x));
    float2 q = p;
    float shine = 0, glint = 0, swell = 0;
    float3 reflected = 0;
    if (mask > 0) {
        float depth = max(0.f,(p.y-shore)/363.f);
        float2 coord = (p-float2(0,shore))/float2(1536,364);
        float2 px = float2(1.f/768,1.f/364);
        float slopeX = waves.sample(linearEdge,coord+float2(px.x,0)).r - waves.sample(linearEdge,coord-float2(px.x,0)).r;
        float slopeY = waves.sample(linearEdge,coord+float2(0,px.y)).r - waves.sample(linearEdge,coord-float2(0,px.y)).r;
        float2 gradient = clamp(float2(slopeX,slopeY),-2.f,2.f);
        float2 w = float2(p.x*.012f, 160*log(1.f+depth*2.f));
        float rip = noise(field,w+float2(t*.32f,-t*.75f))-.5f;
        float fine = noise(field,w*float2(3.8f,2.72f)-float2(t*.85f,1.55f))-.5f;
        float slow = noise(field,w*float2(.53f,.22f)+float2(-t*.13f,t*.32f))-.5f;
        swell = (rip+.65f*fine+.8f*slow);
        float2 normal = float2(swell*12,(slow*4+1.9f*rip+.58f*fine))*(.2f+depth);
        normal += gradient*float2(14,7);
        q += normal * mask;
        q.y = max(q.y,bank(q.x)+.12f);
        shine = mask*(.20f*max(0.f,slopeY) + .13f*abs(slopeX) + .13f*length(gradient));
        glint = mask*smoothstep(.30f,.9f,swell) * (.02f+.15f*exp(-square((p.x-945.f)/163.f)));
        float2 mir = float2(p.x+normal.x*1.33f,shore-(p.y-shore)*1.19f+normal.y*6.f);
        float2 uv = mir/float2(1536,672);
        float glimmer = reflection.sample(linearEdge,uv).r;
        glimmer += .36f*reflection.sample(linearEdge,uv+float2(0,.018f)).r;
        glimmer += .29f*reflection.sample(linearEdge,uv-float2(0,.017f)).r;
        reflected = float3(1,.51f,.092f)*glimmer*mask*(.56f+.45f*rip+.35f*fine);
    }
    float3 c = 0;
    float phase = u.sun.x+u.sun.y;
    if (phase<.9999f) c = paint(lake,q)*(1-phase);
    if (u.sun.x>.0001f) c += paint(day,q)*u.sun.x;
    if (u.sun.y>.0001f) {
        // Register the solar limb to the moon as twilight fades out.
        float2 registered = q-float2(6.2f,0.f)*(1.f-smoothstep(146.f,201.f,distance(q,moon)));
        float3 evening = paint(dusk,registered);
        evening = mix(evening, evening*float3(1.f,1.07f,1.17f)+float3(.025f,.036f,.082f),u.sun.z);
        c += evening*u.sun.y;
        float blueHour = 4.f*u.sun.y*max(0.f,1.f-phase);
        float haze = exp(-square((p.y-shore+47.f)/106.f)-square((p.x-957.f)/280.f));
        c += blueHour*haze*float3(.125f,-.09f,.165f);
    }
    float2 dm = p - moon;
    float r = length(dm);
    if (p.y < shore) {
        // Light flickers across the edge of the maple and a veil of valley mist.
        float leaf = saturate((c.r-c.b)*1.92f);
        float wind = noise(field, p*float2(.016f,.04f)-float2(.76f,.32f)*t);
        c += float3(.145f,.087f,.018f)*leaf*(wind-.48f);
        float valley = exp(-square((p.y-644.f)/15.f))*smoothstep(577.f,860.f,p.x)*(1-smoothstep(653.f,662.f,p.y));
        c += float3(.06f,.13f,.16f)*valley*noise(field,p*float2(.006f,.082f)-float2(.19f,.08f)*t);
        float d = distance(p,float2(555,628));
        c += float3(1.f,.52f,.085f)*exp(-d/22.f)*u.lamp.x;
        c += float3(1.f,.75f,.26f)*exp(-abs(r-142.f+u.sun.x*62.f)/42.f)*(.026f+.016f*sin(t*.94f)+u.clock.z*.22f);
    }
    if (e>.0001f) {
        float y = dot(c,float3(.25,.62,.13));
        float red = saturate(c.r-c.b);
        float3 shadow = c*float3(.27,.14,.32) + float3(.13,.015,.07)*y;
        shadow += float3(.63,.082,.005)*red;
        shadow += float3(.58,.104,.01)*smoothstep(.64f,.98f,y);
        float glow = exp(-square((p.y-661.f)/50.f)-square((p.x-941.f)/385.f));
        shadow += float3(.95,.17,.014)*glow*max(c.g,c.b);
        if (p.y >= shore) {
            float path = exp(-square((p.x-moon.x)/154.f));
            shadow = mix(shadow,(.18f+.98f*y)*float3(.88,.17,.045)+.27f*saturate(swell+.15f)*float3(1,.48,.1),path*y);
        } else {
            shadow += float3(.28,.022,.005)*exp(-abs(r-141.f)/112.f);
        }
        c = mix(c,shadow,night);
        if (r<440.f) c = occult(c,p,t,e,field);
    }
    c += (shine+glint)*mix(float3(.47,.86,1.14),float3(1,.34,.10),night);
    c += reflected;
    float grain = hash(in.pos.xy)-.5f;
    c += grain*.009f;
    return float4(c,1);
}

// Premultiplied ink plus emitted light. The reflected pass renders the same
// lanterns and fireflies into a compact radiance map above the shoreline.
struct Sprite {
    float4 bounds;   // center, half extents
    float4 data;     // rotation, shape, seed, time
    float4 tint;
};
struct Brush {
    float4 pos [[position]];
    float2 st;
    float4 data [[flat]];
    float4 tint [[flat]];
    float2 center [[flat]];
};
constant float2 corners[6] = {{-1,-1},{1,-1},{1,1},{-1,-1},{1,1},{-1,1}};
vertex Brush billboard(uint i [[vertex_id]], uint j [[instance_id]], constant Frame &u [[buffer(0)]],
                       device const Sprite *brushes [[buffer(1)]]) {
    Sprite s = brushes[j];
    float2 uv = corners[i];
    float2 d = uv*s.bounds.zw;
    float cs = cos(s.data.x), sn = sin(s.data.x);
    float2 p = s.bounds.xy + float2(cs*d.x-sn*d.y, sn*d.x+cs*d.y);
    float2 v = (p-u.view.xy)/u.view.zw;
    return {float4(v*float2(2,-2)+float2(-1,1),0,1),uv,s.data,s.tint,s.bounds.xy};
}
float4 lantern(float2 st, float seed, float time) {
    float2 p = st*4.4f;
    float flick = .93f + .06f*sin(time*4+seed) + .045f*cos(time*7.3f+seed);
    float light = length(p*float2(.95f,.88f)-float2(0,.26f));
    float3 halo = (exp(-light*1.15f)*float3(.96f,.265f,.014f) + exp(-light*2)*float3(.68f,.34f,.015f))*flick;
    halo *= 1-smoothstep(.48f,1.f,length(st));
    if (max(abs(p.x),abs(p.y))>1.24f) return float4(halo,0);
    float x = p.x;
    float y = p.y - .079f*(1.f-square(x));
    float width = .74f-.09f*y+.053f*(1-y*y);
    float edge = max(abs(x)-width,max(-y-1,y-1));
    float aa = max(.015f,fwidth(edge)*.63f);
    float alpha = 1.f-smoothstep(-aa,aa,edge);
    float facet = .08f*smoothstep(.34f,.37f,abs(x+.045f));
    float paper = .995f+.022f*sin(y*46.f);
    float core = exp(-square(x*1.57f)-square((y-.58f)*1.1f))*flick;
    float3 shell = mix(float3(.89f,.12f,.018f),float3(1.f,.61f,.055f),saturate(.45f+.4f*y+core));
    shell *= paper-facet;
    shell += float3(.45f,.53f,.53f)*core + float3(.1,.24,.12)*exp(-abs(y-.88f)*21.f);
    shell *= 1.f-.48f*smoothstep(.935f,.976f,abs(y));
    float base = length(float2(p.x/.63f,(p.y-1.018f)/.09f));
    shell += float3(1,.66,.22)*saturate(1.f-base);
    return float4(halo*(1-.71f*alpha)+shell*alpha,alpha);
}
float4 maple(float2 p, float3 tint, float seed) {
    // Serrated lobes, translucent ribs and a fine curved petiole.
    p.y -= .27f;
    float r = length(p), a = atan2(p.x,-p.y);
    float lobe = round(a/.72f);
    float rel = a-lobe*.72f;
    float span = 1.09f - .057f*abs(lobe) - .046f*square(lobe);
    float across = abs(r*sin(rel));
    float h = r*cos(rel)/max(.04f,span);
    float edge = .155f*(1.f-h)*span + .067f*span*exp(-square((h-.39f)*6.f));
    edge += .031f*span*fract(h*6.f);
    float cut = min(edge-across,span-r);
    if (abs(lobe)>3) cut=-1;
    float rib = .20f*exp(-across*74.f);
    float stem = min(.021f-abs(p.x-.16f*p.y*p.y),min(.69f-p.y,p.y+.08f));
    float aa = max(.006f,.62f*fwidth(r));
    float alpha = smoothstep(-aa,aa,max(stem,cut));
    float3 color = tint*(.63f+.4f*r+.11f*cos(lobe*2+seed))+float3(1,.35,.06)*rib;
    return float4(color*alpha,alpha);
}
float segmentDist(float2 p,float2 start,float2 end) {
    float2 d=end-start;
    return length(p-start-d*saturate(dot(p-start,d)/dot(d,d)));
}
fragment float4 dab(Brush in [[stage_in]], constant Frame &frame [[buffer(0)]],
                    texture2d<float> nightSky [[texture(0)]], texture2d<float> sunSky [[texture(4)]],
                    texture2d<float> duskSky [[texture(5)]]) {
    float2 p = in.st;
    float3 rgb = in.tint.rgb;
    float alpha = in.tint.a;
    float r = length(p);
    int type = int(in.data.y);
    if (type==5) {
        float wing = in.data.z;
        float2 q = float2(p.x,abs(p.y));
        float2 elbow = float2(.18f+.13f*wing,.38f+.12f*wing);
        float2 tip = float2(-.34f+.38f*wing,.73f+.2f*wing);
        float body = length(q*float2(.66f,1.65f))-.235f;
        float d = min(segmentDist(q,float2(0),elbow)-.14f,segmentDist(q,elbow,tip)-.09f);
        float aa = max(.045f,length(dfdx(p))*.64f);
        float cover = 1.f-smoothstep(-aa,aa,min(body,d));
        float2 uv = in.center/size;
        float3 bg = nightSky.sample(linearEdge,uv).rgb*(1-frame.sun.x-frame.sun.y);
        if (frame.sun.x>.001f) bg += sunSky.sample(linearEdge,uv).rgb*frame.sun.x;
        if (frame.sun.y>.001f) bg += duskSky.sample(linearEdge,uv).rgb*frame.sun.y;
        float br = dot(bg,float3(.28f,.57f,.15f))*(1.f-.79f*frame.clock.y);
        float glow = (1-smoothstep(.155f,.355f,br))*(1.f-.84f*frame.sun.x);
        float3 ink = mix(float3(.012f,.014f,.057f),rgb*(.59f+.32f*wing),glow);
        return float4(ink,1)*cover*alpha;
    }
    if (type==1) return lantern(p,in.data.z,in.data.w)*alpha;
    if (type==2) return maple(p,rgb,in.data.z)*alpha;
    if (type==3) {
        float along = p.x*.5f+.5f;
        float d = length(float2((p.x-.89f)*11.f,p.y));
        float tail = smoothstep(0.f,.96f,along)*(1-smoothstep(.89f,.93f,p.x));
        float stripe = exp(-abs(p.y)*43.f)+.19f*exp(-abs(p.y)*6.f);
        float3 c = rgb*(stripe*tail+1.4f*exp(-d*4.f)) + float3(1.f)*exp(-d*28.f);
        return float4(c*alpha,0);
    }
    if (type==4) {
        float cross = (exp(-abs(p.x)*65.f)+exp(-abs(p.y)*45.f))*exp(-r*3.8f);
        return float4(rgb*(exp(-r*13.f)*2.2f+cross*.68f+exp(-r*4.f)*.25f)*alpha,0);
    }
    float b = exp(-r*r*115.f);
    float3 c = rgb*(b+exp(-r*4.7f)*.63f) + b*b*float3(.65f,.48f,.20f);
    return float4(c*alpha*(1-smoothstep(.75f,1.f,r)),0);
}

struct Feather { float4 xy; float4 color; };
struct Silk { float4 pos [[position]]; float4 color; };
vertex Silk bird(uint i [[vertex_id]], constant Frame &u [[buffer(0)]], device const Feather *verts [[buffer(1)]]) {
    float2 p = (verts[i].xy.xy-u.view.xy)/u.view.zw;
    return { float4(p*float2(2,-2)+float2(-1,1),0,1), verts[i].color };
}
fragment float4 feather(Silk in [[stage_in]]) {
    return float4(in.color.rgb*in.color.a, in.color.a);
}
