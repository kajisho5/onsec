// 背景エフェクト 20種の試作（WebGL2、外部ライブラリなし）
// u_t: 経過秒、u_sec: 正しい時刻の秒の端数(0〜1)、u_min: 分の中の位置(0〜1)
export const COMMON = `#version 300 es
precision highp float;
uniform vec2 u_res; uniform float u_t; uniform float u_sec; uniform float u_min;
uniform vec3 u_bg; uniform vec3 u_fg; uniform float u_int;
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);vec2 u=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),u.x),u.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*noise(p);p=p*2.03+vec2(17.1,9.2);a*=.5;}return v;}
uint pcg(uint v){uint st=v*747796405u+2891336453u;uint w=((st>>((st>>28u)+4u))^st)*277803737u;return (w>>22u)^w;}
float rnd(float s,float k){return float(pcg(uint(s)*64u+uint(k*10.)))/4294967295.;}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
`;
const FRAG = (body) => COMMON + `out vec4 o;
void main(){vec2 uv=gl_FragCoord.xy/u_res;vec2 p=(gl_FragCoord.xy-.5*u_res)/u_res.y;float t=u_t;float v=0.;
${body}
o=vec4(mix(u_bg,u_fg,clamp(v,0.,1.)*u_int),1.);}`;

export const EFFECTS = [
 // ---- 波 ----
 {id:'ripple',name:'さざ波',group:'波',frag:FRAG(`
  float y=p.y*14.+sin(p.x*2.2+t*.6)*1.4+sin(p.x*5.1-t*.4)*.5;
  v=pow(.5+.5*sin(y),24.)*.32;`)},
 {id:'swell',name:'うねり',group:'波',frag:FRAG(`
  vec2 q=vec2(fbm(p*1.6+t*.05),fbm(p*1.6+vec2(5.2,1.3)-t*.04));
  v=fbm(p*1.8+2.5*q+t*.03);v=smoothstep(.35,.9,v)*.45;`)},
 {id:'contour',name:'等高線',group:'波',frag:FRAG(`
  float h=fbm(p*1.4+vec2(t*.02,-t*.015))*9.;float f=abs(fract(h)-.5);
  v=(1.-smoothstep(.0,.05,f))*.5;`)},
 {id:'aurora',name:'オーロラ',group:'波',frag:FRAG(`
  float x=p.x*1.3;float c=0.;
  for(int i=0;i<3;i++){float fi=float(i);float w=sin(x*(2.+fi)+t*(.15+fi*.05)+fi*2.)*.18+fbm(vec2(x*2.+fi,t*.08))*.3-.1+fi*.08;
   c+=exp(-pow((p.y-w)*7.,2.))*smoothstep(-.6,.4,p.y)*(.55-fi*.12);}
  v=c*.45;`)},
 {id:'caustic',name:'水面のきらめき',group:'波',frag:FRAG(`
  vec2 q=p*3.;float c=0.;
  for(int n=0;n<3;n++){float fn=float(n);q=q*rot(.7)+vec2(sin(t*.2+fn),cos(t*.17+fn*2.));
   c+=pow(abs(sin(q.x*2.+sin(q.y*1.7+t*.3)))*abs(sin(q.y*2.3+sin(q.x*1.3-t*.25))),6.);}
  v=c*.45;`)},
 // ---- 幾何学 ----
 {id:'moire',name:'格子のモアレ',group:'幾何学',frag:FRAG(`
  vec2 a=p*rot(t*.02)*28.;vec2 b=p*rot(-t*.017+.05)*28.6;
  float g1=max(smoothstep(.42,.5,abs(fract(a.x)-.5)),smoothstep(.42,.5,abs(fract(a.y)-.5)));
  float g2=max(smoothstep(.42,.5,abs(fract(b.x)-.5)),smoothstep(.42,.5,abs(fract(b.y)-.5)));
  v=(g1*g2)*.5+ (g1+g2)*.04;`)},
 {id:'pulse',name:'秒の波紋',group:'幾何学',frag:FRAG(`
  float r=length(p);float c=0.;
  for(int k=0;k<4;k++){float age=u_sec+float(k);float rad=age*.45;
   c+=exp(-pow((r-rad)*40.,2.))*(1.-age/4.);}
  v=c*.6;`)},
 {id:'hex',name:'六角形の呼吸',group:'幾何学',frag:FRAG(`
  vec2 q=p*9.;vec2 r=vec2(1.,1.732);vec2 h=r*.5;
  vec2 a=mod(q,r)-h;vec2 b=mod(q-h,r)-h;vec2 gv=dot(a,a)<dot(b,b)?a:b;vec2 id=q-gv;
  float e=max(abs(gv.x)*.866+abs(gv.y)*.5,abs(gv.y));
  float br=noise(id*.35+t*.12);float edge=smoothstep(.47,.5,e);
  v=edge*.16+(1.-edge)*br*br*.14;`)},
 {id:'voronoi',name:'細胞の漂い',group:'幾何学',frag:FRAG(`
  vec2 q=p*4.;vec2 i=floor(q),f=fract(q);float d1=8.,d2=8.;
  for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(x,y);vec2 o2=vec2(hash(i+g),hash(i+g+3.7));
   o2=.5+.45*sin(t*.25+6.28*o2);float d=length(g+o2-f);if(d<d1){d2=d1;d1=d;}else if(d<d2)d2=d;}
  v=(1.-smoothstep(0.,.06,d2-d1))*.45;`)},
 {id:'scan',name:'走査線',group:'幾何学',frag:FRAG(`
  float lines=.5+.5*sin(gl_FragCoord.y*1.2);float sweep=exp(-pow((uv.y-(1.-u_sec))*9.,2.));
  v=lines*.08+sweep*.35;`)},
 {id:'radial',name:'分の放射線',group:'幾何学',frag:FRAG(`
  float a=atan(p.x,p.y)/6.2832+.5;float k=fract(a*60.);float r=length(p);
  float line=1.-smoothstep(0.,.06,abs(k-.5)-.44);
  float sweep=fract(a-u_min);float trail=exp(-sweep*10.);
  v=line*smoothstep(.15,.6,r)*(.08+trail*.32);`)},
 {id:'stripes',name:'斜めの縞',group:'幾何学',frag:FRAG(`
  float s=(p.x+p.y)*10.+t*.4;float w=.5+.5*sin(s);
  v=smoothstep(.85,1.,w)*.3*(.6+.4*sin(p.x*2.+t*.2));`)},
 // ---- 粒子 ----
 {id:'flow',name:'粒子の流れ',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);vec2 seed=vec2(rnd(s,1.7),rnd(s,9.1));
  float sp=.02+.03*rnd(s,4.4);float x=fract(seed.x+t*sp);
  float y=seed.y+.08*sin(x*9.+seed.y*20.+t*.3)+.05*(fbm(vec2(x*3.,seed.y*4.))-.5);
  pos=vec2(x,y)*2.-1.;size=1.6+1.6*rnd(s,2.2);alpha=.45+.45*sin(3.1416*x);`},
 {id:'stars',name:'星空',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);vec3 r=vec3(rnd(s,1.),rnd(s,2.),rnd(s,3.));
  float z=.2+.8*r.z;vec2 q=fract(r.xy+vec2(t*.004/z,0.));pos=q*2.-1.;
  size=(1.4+2.4*(1.-z));alpha=(.35+.6*(1.-z))*(.6+.4*sin(t*2.+s));`},
 {id:'galaxy',name:'渦巻き',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);float r=pow(rnd(s,5.),.6)*1.15;float arm=floor(rnd(s,6.)*3.);
  float a=r*5.5+arm*2.094-t*.06/(r+.3)+(rnd(s,7.)-.5)*.5/(r+.2)*.3;
  vec2 q=vec2(cos(a),sin(a))*r;q.x*=u_res.y/u_res.x;pos=q*vec2(1.,.9);
  size=1.6+1.6*rnd(s,8.);alpha=.35+.6*(1.-r);`},
 {id:'snow',name:'雪',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);float z=.25+.75*rnd(s,3.);
  float y=fract(rnd(s,1.)-t*.03*z);float x=fract(rnd(s,2.)+.02*sin(t*.5*z+s));
  pos=vec2(x,y)*2.-1.;size=(.8+2.6*z);alpha=.2+.5*z;`},
 {id:'surface',name:'粒子の波面',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);float gx=mod(s,200.)/199.-.5;float gz=floor(s/200.)/99.;
  float h=.08*sin(gx*9.+t*.8)+.06*sin(gz*11.-t*.6)+.04*sin((gx+gz)*17.+t);
  float zz=1.2+gz*3.;vec2 q=vec2(gx*3.2/zz,(h-.35)/zz*1.8);
  q.x*=u_res.y/u_res.x*1.8;pos=q*1.6;size=2.2/zz*1.8;alpha=.75*(1.-gz*.7);`},
 {id:'attract',name:'秒の引力',group:'粒子',points:20000,vert:`
  float s=float(gl_VertexID);float a=rnd(s,1.)*6.2832+t*(.05+.1*rnd(s,2.));
  float base=.15+.85*sqrt(rnd(s,3.));float pull=1.-.18*exp(-u_sec*6.);
  vec2 q=vec2(cos(a),sin(a))*base*pull;q.x*=u_res.y/u_res.x;pos=q*vec2(1.25,1.05);
  size=1.5+1.5*rnd(s,4.);alpha=.3+.5*(1.-base*.6);`},
 // ---- 光と質感 ----
 {id:'gradient',name:'ゆらぐ光',group:'光',frag:FRAG(`
  vec2 c1=vec2(sin(t*.07)*.6,cos(t*.05)*.3);vec2 c2=vec2(cos(t*.06+2.)*.7,sin(t*.08+1.)*.35);
  v=exp(-dot(p-c1,p-c1)*2.2)*.22+exp(-dot(p-c2,p-c2)*3.)*.16;`)},
 {id:'bokeh',name:'光の玉',group:'光',frag:FRAG(`
  float c=0.;for(int i=0;i<24;i++){float fi=float(i);vec2 c0=vec2(hash(vec2(fi,1.))*2.-1.,hash(vec2(fi,2.))*1.2-.6);
   c0.x*=u_res.x/u_res.y*.5;c0+=vec2(sin(t*.05+fi),cos(t*.04+fi*1.3))*.15;float r=.04+.09*hash(vec2(fi,3.));
   float d=length(p-c0);c+=(1.-smoothstep(r*.85,r,d))*(.07+.07*hash(vec2(fi,4.)));}
  v=c;`)},
];

export const PVERT = (body) => COMMON + `out float v_a;void main(){vec2 pos;float size;float alpha;float t=u_t;
${body}
gl_Position=vec4(pos,0.,1.);gl_PointSize=size*u_res.y/700.;v_a=alpha;}`;
export const PFRAG = `#version 300 es
precision highp float;uniform vec3 u_fg;uniform float u_int;in float v_a;out vec4 o;
void main(){vec2 c=gl_PointCoord-.5;float d=length(c);float a=smoothstep(.5,.2,d)*v_a*u_int;o=vec4(u_fg*a,a);}`;
export const QVERT = `#version 300 es
void main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}`;
