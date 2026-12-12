// 背景エフェクト 20種（WebGL2 のシェーダー。外部ライブラリなし）
//
// 決まり：
// - canvas は透明で、背景（色・画像）の上に重ねる。
// - 全画面の種類は、明るさの値 v（0〜0.5 に収める）× 強さ の濃さで指定色を重ねる。
// - 粒子の種類は、1粒の濃さを 0.5 × 強さ までにして、背景の上に重ねる。粒が重なった所はこれより明るくなる。
// - u_t：速さを掛けた経過秒。u_sec：秒の中の位置（0〜1）。u_min：分の中の位置（0〜1）。
//   「秒に合わせて動かす」がオンなら u_sec と u_min は正しい時刻から作り、オフなら u_t から作る。
import { L } from '../i18n';
import type { EffectId } from '../appearance/appearance';

export type EffectGroup = '波' | '幾何学' | '粒子' | '光';
const GROUP_EN: Record<EffectGroup, string> = { 波: 'Waves', 幾何学: 'Geometric', 粒子: 'Particles', 光: 'Light' };
/** エフェクトの種類の表示名（id は日本語のまま） */
export const effectGroupLabel = (g: EffectGroup): string => L(g, GROUP_EN[g]);

export type EffectDef = {
  id: EffectId;
  name: string;
  group: EffectGroup;
  /** 正しい秒に合わせて動く種類 */
  usesSecond: boolean;
} & ({ kind: 'field'; frag: string } | { kind: 'points'; vert: string });

const COMMON = `#version 300 es
precision highp float;
uniform vec2 u_res; uniform float u_t; uniform float u_sec; uniform float u_min; uniform float u_n;
uniform vec3 u_fg; uniform float u_int;
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);vec2 u=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),u.x),u.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*noise(p);p=p*2.03+vec2(17.1,9.2);a*=.5;}return v;}
uint pcg(uint v){uint st=v*747796405u+2891336453u;uint w=((st>>((st>>28u)+4u))^st)*277803737u;return (w>>22u)^w;}
float rnd(float s,float k){return float(pcg(uint(s)*64u+uint(k*10.)))/4294967295.;}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
`;

const field = (body: string): string => `${COMMON}out vec4 o;
void main(){vec2 uv=gl_FragCoord.xy/u_res;vec2 p=(gl_FragCoord.xy-.5*u_res)/u_res.y;float t=u_t;float v=0.;
${body}
float fxA=clamp(v,0.,.5)*u_int;o=vec4(u_fg*fxA,fxA);}`;

export const POINTS_VERT = (body: string): string => `${COMMON}out float v_a;
void main(){vec2 pos;float size;float alpha;float t=u_t;
${body}
gl_Position=vec4(pos,0.,1.);gl_PointSize=size*u_res.y/700.;v_a=alpha;}`;

export const POINTS_FRAG = `#version 300 es
precision highp float;uniform vec3 u_fg;uniform float u_int;in float v_a;out vec4 o;
void main(){vec2 c=gl_PointCoord-.5;float a=smoothstep(.5,.2,length(c))*clamp(v_a,0.,1.)*.5*u_int;o=vec4(u_fg*a,a);}`;

export const FULLSCREEN_VERT = `#version 300 es
void main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}`;

export const EFFECTS: readonly EffectDef[] = [
  // ---- 波 ----
  { id: 'ripple', name: L('さざ波', 'Ripples'), group: '波', usesSecond: false, kind: 'field', frag: field(`
  float y=p.y*14.+sin(p.x*2.2+t*.6)*1.4+sin(p.x*5.1-t*.4)*.5;
  v=pow(.5+.5*sin(y),24.)*.32;`) },
  { id: 'swell', name: L('うねり', 'Swell'), group: '波', usesSecond: false, kind: 'field', frag: field(`
  vec2 q=vec2(fbm(p*1.6+t*.05),fbm(p*1.6+vec2(5.2,1.3)-t*.04));
  v=fbm(p*1.8+2.5*q+t*.03);v=smoothstep(.35,.9,v)*.45;`) },
  { id: 'contour', name: L('等高線', 'Contours'), group: '波', usesSecond: false, kind: 'field', frag: field(`
  float h=fbm(p*1.4+vec2(t*.02,-t*.015))*9.;float f=abs(fract(h)-.5);
  v=(1.-smoothstep(.0,.05,f))*.5;`) },
  { id: 'aurora', name: L('オーロラ', 'Aurora'), group: '波', usesSecond: false, kind: 'field', frag: field(`
  float x=p.x*1.3;float c=0.;
  for(int i=0;i<3;i++){float fi=float(i);float w=sin(x*(2.+fi)+t*(.15+fi*.05)+fi*2.)*.18+fbm(vec2(x*2.+fi,t*.08))*.3-.1+fi*.08;
   c+=exp(-pow((p.y-w)*7.,2.))*smoothstep(-.6,.4,p.y)*(.55-fi*.12);}
  v=c*.45;`) },
  { id: 'caustic', name: L('水面のきらめき', 'Caustics'), group: '波', usesSecond: false, kind: 'field', frag: field(`
  vec2 q=p*3.;float c=0.;
  for(int n=0;n<3;n++){float fn=float(n);q=q*rot(.7)+vec2(sin(t*.2+fn),cos(t*.17+fn*2.));
   c+=pow(abs(sin(q.x*2.+sin(q.y*1.7+t*.3)))*abs(sin(q.y*2.3+sin(q.x*1.3-t*.25))),6.);}
  v=c*.35;`) },
  // ---- 幾何学 ----
  { id: 'moire', name: L('格子のモアレ', 'Moiré'), group: '幾何学', usesSecond: false, kind: 'field', frag: field(`
  vec2 a=p*rot(t*.02)*28.;vec2 b=p*rot(-t*.017+.05)*28.6;
  float g1=max(smoothstep(.42,.5,abs(fract(a.x)-.5)),smoothstep(.42,.5,abs(fract(a.y)-.5)));
  float g2=max(smoothstep(.42,.5,abs(fract(b.x)-.5)),smoothstep(.42,.5,abs(fract(b.y)-.5)));
  v=(g1*g2)*.42+(g1+g2)*.04;`) },
  { id: 'pulse', name: L('秒の波紋', 'Second Pulse'), group: '幾何学', usesSecond: true, kind: 'field', frag: field(`
  float r=length(p);float c=0.;
  for(int k=0;k<4;k++){float age=u_sec+float(k);float rad=age*.45;
   c+=exp(-pow((r-rad)*40.,2.))*(1.-age/4.);}
  v=c*.5;`) },
  { id: 'hex', name: L('六角形の呼吸', 'Breathing Hexes'), group: '幾何学', usesSecond: false, kind: 'field', frag: field(`
  vec2 q=p*9.;vec2 r=vec2(1.,1.732);vec2 h=r*.5;
  vec2 a=mod(q,r)-h;vec2 b=mod(q-h,r)-h;vec2 gv=dot(a,a)<dot(b,b)?a:b;vec2 id=q-gv;
  float e=max(abs(gv.x)*.866+abs(gv.y)*.5,abs(gv.y));
  float br=noise(id*.35+t*.12);float edge=smoothstep(.47,.5,e);
  v=edge*.16+(1.-edge)*br*br*.14;`) },
  { id: 'voronoi', name: L('細胞の漂い', 'Drifting Cells'), group: '幾何学', usesSecond: false, kind: 'field', frag: field(`
  vec2 q=p*4.;vec2 i=floor(q),f=fract(q);float d1=8.,d2=8.;
  for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(x,y);vec2 o2=vec2(hash(i+g),hash(i+g+3.7));
   o2=.5+.45*sin(t*.25+6.28*o2);float d=length(g+o2-f);if(d<d1){d2=d1;d1=d;}else if(d<d2)d2=d;}
  v=(1.-smoothstep(0.,.06,d2-d1))*.45;`) },
  { id: 'scan', name: L('走査線', 'Scanlines'), group: '幾何学', usesSecond: true, kind: 'field', frag: field(`
  float lines=.5+.5*sin(gl_FragCoord.y*1.2);float sweep=exp(-pow((uv.y-(1.-u_sec))*9.,2.));
  v=lines*.08+sweep*.35;`) },
  { id: 'radial', name: L('分の放射線', 'Minute Rays'), group: '幾何学', usesSecond: true, kind: 'field', frag: field(`
  // a：12時の方向を 0 に、時計回りに 0〜1。線は60本の細い線で、0秒の線がちょうど12時の向き。
  // 今の秒の線を頭にして、反時計回りへ尾を引いて明るくする。頭は秒ごとに1本ずつ進む（00秒で12時の線が光る）
  float a=fract(atan(p.x,p.y)/6.2832);float k=fract(a*60.);float r=length(p);
  float line=smoothstep(.40,.47,abs(k-.5));
  float head=(floor(u_min*60.)+.5)/60.;
  float sweep=fract(head-a);float trail=exp(-sweep*10.);
  v=line*smoothstep(.15,.6,r)*(.08+trail*.32);`) },
  { id: 'stripes', name: L('斜めの縞', 'Diagonal Stripes'), group: '幾何学', usesSecond: false, kind: 'field', frag: field(`
  float s=(p.x+p.y)*10.+t*.4;float w=.5+.5*sin(s);
  v=smoothstep(.85,1.,w)*.3*(.6+.4*sin(p.x*2.+t*.2));`) },
  // ---- 粒子 ----
  // 流れ：粒ごとに独立した乱数で高さを決め、流れの曲がりは場所だけで決める（粒どうしの並びに筋が出ないように）
  { id: 'flow', name: L('粒子の流れ', 'Particle Flow'), group: '粒子', usesSecond: false, kind: 'points', vert: `
  float s=float(gl_VertexID);float y0=rnd(s,9.1);float sp=.02+.03*rnd(s,4.4);float x=fract(rnd(s,1.7)+t*sp);
  float bend=fbm(vec2(x*2.5+t*.02,y0*3.))-.5;
  float y=y0+.10*bend+.03*sin(x*6.2832*1.5+y0*13.+t*.25);
  pos=vec2(x,y)*2.-1.;size=1.6+1.6*rnd(s,2.2);alpha=.5+.5*sin(3.1416*x);` },
  { id: 'stars', name: L('星空', 'Starfield'), group: '粒子', usesSecond: false, kind: 'points', vert: `
  float s=float(gl_VertexID);vec3 r=vec3(rnd(s,1.),rnd(s,2.),rnd(s,3.));
  float z=.2+.8*r.z;vec2 q=fract(r.xy+vec2(t*.004/z,0.));pos=q*2.-1.;
  size=(1.4+2.4*(1.-z));alpha=(.4+.6*(1.-z))*(.6+.4*sin(t*2.+s));` },
  { id: 'galaxy', name: L('渦巻き', 'Galaxy'), group: '粒子', usesSecond: false, kind: 'points', vert: `
  float s=float(gl_VertexID);float r=pow(rnd(s,5.),.6)*1.15;float arm=floor(rnd(s,6.)*3.);
  float a=r*5.5+arm*2.094-t*.06/(r+.3)+(rnd(s,7.)-.5)*.5/(r+.2)*.3;
  vec2 q=vec2(cos(a),sin(a))*r;q.x*=u_res.y/u_res.x;pos=q*vec2(1.,.9);
  size=1.6+1.6*rnd(s,8.);alpha=.4+.6*(1.-r);` },
  { id: 'snow', name: L('雪', 'Snow'), group: '粒子', usesSecond: false, kind: 'points', vert: `
  float s=float(gl_VertexID);float z=.25+.75*rnd(s,3.);
  float y=fract(rnd(s,1.)-t*.03*z);float x=fract(rnd(s,2.)+.02*sin(t*.5*z+s));
  pos=vec2(x,y)*2.-1.;size=(.8+2.6*z);alpha=.3+.6*z;` },
  { id: 'surface', name: L('粒子の波面', 'Particle Waves'), group: '粒子', usesSecond: false, kind: 'points', vert: `
  float s=float(gl_VertexID);float cols=floor(sqrt(u_n*2.));float rows=floor(u_n/cols);
  float gx=mod(s,cols)/(cols-1.)-.5;float gz=floor(s/cols)/max(rows-1.,1.);
  float h=.08*sin(gx*9.+t*.8)+.06*sin(gz*11.-t*.6)+.04*sin((gx+gz)*17.+t);
  float zz=1.2+gz*3.;vec2 q=vec2(gx*3.2/zz,(h-.35)/zz*1.8);
  q.x*=u_res.y/u_res.x*1.8;pos=q*1.6;size=2.2/zz*1.8*sqrt(20000./u_n);alpha=.9*(1.-gz*.7);` },
  { id: 'attract', name: L('秒の引力', 'Second Gravity'), group: '粒子', usesSecond: true, kind: 'points', vert: `
  float s=float(gl_VertexID);float a=rnd(s,1.)*6.2832+t*(.05+.1*rnd(s,2.));
  float base=.15+.85*sqrt(rnd(s,3.));float pull=1.-.18*exp(-u_sec*6.);
  vec2 q=vec2(cos(a),sin(a))*base*pull;q.x*=u_res.y/u_res.x;pos=q*vec2(1.25,1.05);
  size=1.5+1.5*rnd(s,4.);alpha=.4+.5*(1.-base*.6);` },
  // ---- 光 ----
  { id: 'gradient', name: L('ゆらぐ光', 'Shifting Light'), group: '光', usesSecond: false, kind: 'field', frag: field(`
  vec2 c1=vec2(sin(t*.07)*.6,cos(t*.05)*.3);vec2 c2=vec2(cos(t*.06+2.)*.7,sin(t*.08+1.)*.35);
  v=exp(-dot(p-c1,p-c1)*2.2)*.22+exp(-dot(p-c2,p-c2)*3.)*.16;`) },
  { id: 'bokeh', name: L('光の玉', 'Bokeh'), group: '光', usesSecond: false, kind: 'field', frag: field(`
  float c=0.;for(int i=0;i<24;i++){float fi=float(i);vec2 c0=vec2(hash(vec2(fi,1.))*2.-1.,hash(vec2(fi,2.))*1.2-.6);
   c0.x*=u_res.x/u_res.y*.5;c0+=vec2(sin(t*.05+fi),cos(t*.04+fi*1.3))*.15;float r=.04+.09*hash(vec2(fi,3.));
   float d=length(p-c0);c+=(1.-smoothstep(r*.85,r,d))*(.07+.07*hash(vec2(fi,4.)));}
  v=c;`) },
];

export const effectById = (id: EffectId): EffectDef => {
  const e = EFFECTS.find((x) => x.id === id);
  if (!e) throw new Error(`知らないエフェクトです: ${id}`);
  return e;
};
