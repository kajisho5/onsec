// エフェクトを描く本体。メインのスレッドでも Worker（OffscreenCanvas）でも同じものを使う。
import type { EffectId } from '../appearance/appearance';
import { FULLSCREEN_VERT, POINTS_FRAG, POINTS_VERT, effectById } from './catalog';

export type RenderParams = {
  id: EffectId | 'none';
  strength: number;
  speed: number;
  color: [number, number, number]; // 0〜1
  particles: number;
  syncToSecond: boolean;
  lowPower: boolean;
};

type Program = { prog: WebGLProgram; loc: Record<string, WebGLUniformLocation | null>; points: boolean };
const UNIFORMS = ['u_res', 'u_t', 'u_sec', 'u_min', 'u_n', 'u_fg', 'u_int'] as const;

/** 文脈が失われていたことを、準備の途中から知らせる印 */
const LOST = Symbol('webgl-context-lost');

export class EffectRenderer {
  private gl: WebGL2RenderingContext | null = null;
  private programs = new Map<EffectId, Program>();
  private vao: WebGLVertexArrayObject | null = null;
  private params: RenderParams | null = null;
  private t = 0;
  private lastNow: number | null = null;

  constructor(private readonly canvas: HTMLCanvasElement | OffscreenCanvas) {
    canvas.addEventListener('webglcontextlost', (e) => {
      e.preventDefault(); // 復帰できるようにする
      this.gl = null;
      this.programs.clear();
    });
    canvas.addEventListener('webglcontextrestored', () => this.init());
    this.init();
  }

  get ok(): boolean {
    return this.gl !== null;
  }

  private init(): void {
    const gl = this.canvas.getContext('webgl2', {
      alpha: true,
      premultipliedAlpha: true,
      antialias: false,
      depth: false,
      stencil: false,
    }) as WebGL2RenderingContext | null;
    if (!gl) return;
    this.gl = gl;
    this.vao = gl.createVertexArray();
    gl.bindVertexArray(this.vao);
    gl.disable(gl.DEPTH_TEST);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  setParams(p: RenderParams): void {
    this.params = p;
  }

  /** 描画の準備。GPU の文脈が失われているとき（復帰の知らせを待つ間）は null を返す */
  private program(id: EffectId): Program | null {
    const hit = this.programs.get(id);
    if (hit) return hit;
    const gl = this.gl!;
    const def = effectById(id);
    const points = def.kind === 'points';
    const compile = (type: number, src: string): WebGLShader => {
      const sh = gl.createShader(type)!;
      gl.shaderSource(sh, src);
      gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
        // 文脈が失われると、どのシェーダーも準備に失敗する（理由は null）。これは描けない端末ではないので止めない
        if (gl.isContextLost()) throw LOST;
        throw new Error(`シェーダーの準備に失敗しました（${id}）: ${gl.getShaderInfoLog(sh)}`);
      }
      return sh;
    };
    let prog: WebGLProgram;
    try {
      prog = gl.createProgram()!;
      gl.attachShader(prog, compile(gl.VERTEX_SHADER, points ? POINTS_VERT(def.vert) : FULLSCREEN_VERT));
      gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, points ? POINTS_FRAG : def.frag));
      gl.linkProgram(prog);
      if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
        if (gl.isContextLost()) throw LOST;
        throw new Error(`シェーダーの準備に失敗しました（${id}）: ${gl.getProgramInfoLog(prog)}`);
      }
    } catch (err) {
      if (err === LOST) return null;
      throw err;
    }
    const loc: Program['loc'] = {};
    for (const u of UNIFORMS) loc[u] = gl.getUniformLocation(prog, u);
    const p = { prog, loc, points };
    this.programs.set(id, p);
    return p;
  }

  /**
   * 1コマ描く。
   * @param now この実行環境の performance.now()
   * @param epochMs 正しい時刻（UNIX ms）
   */
  frame(now: number, epochMs: number): void {
    const gl = this.gl;
    const p = this.params;
    const dt = this.lastNow === null ? 0 : Math.min(0.1, (now - this.lastNow) / 1000);
    this.lastNow = now;
    // 文脈が失われた知らせ（webglcontextlost）は後から届くので、ここでも確かめる
    if (!gl || !p || gl.isContextLost()) return;
    gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    if (p.id === 'none' || p.strength <= 0) return;
    this.t += dt * p.speed;
    const pr = this.program(p.id);
    if (!pr) return;
    gl.useProgram(pr.prog);
    const ms = ((epochMs % 60000) + 60000) % 60000;
    const sec = p.syncToSecond ? (ms % 1000) / 1000 : this.t % 1;
    const min = p.syncToSecond ? ms / 60000 : (this.t / 60) % 1;
    gl.uniform2f(pr.loc.u_res!, gl.drawingBufferWidth, gl.drawingBufferHeight);
    gl.uniform1f(pr.loc.u_t!, this.t);
    gl.uniform1f(pr.loc.u_sec!, sec);
    gl.uniform1f(pr.loc.u_min!, min);
    gl.uniform1f(pr.loc.u_n!, p.particles);
    gl.uniform3f(pr.loc.u_fg!, ...p.color);
    gl.uniform1f(pr.loc.u_int!, p.strength);
    if (pr.points) {
      gl.enable(gl.BLEND);
      gl.drawArrays(gl.POINTS, 0, p.particles);
    } else {
      gl.disable(gl.BLEND);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    }
  }
}

/**
 * 描画の繰り返し。省電力（30コマ）と、重すぎるときの自動の軽量化をここで行う。
 * 重さは描画の間隔で測る（GPU が追いつかないと間隔が延びる）。
 */
export type Reduction = { what: 'particles'; from: number; to: number } | { what: 'resolution'; from: number; to: number };

const SLOW_MS = 22; // これより間隔が長い（45コマ／秒を下回る）状態が続いたら重いとみなす
const WINDOW_MS = 3000;

export class FrameLoop {
  private running = false;
  private handle = 0;
  private lastDraw = -Infinity;
  private lastTick: number | null = null;
  private sumInterval = 0;
  private count = 0;
  private windowStart = 0;
  private quietUntil = 0;
  /** 解像度の倍率（端末の画素の倍率。上限 2。重いときは 1 に下げる） */
  scale = 1;

  constructor(
    private readonly renderer: EffectRenderer,
    private readonly raf: (cb: (t: number) => void) => number,
    private readonly caf: (h: number) => void,
    private readonly now: () => number,
    private readonly epoch: () => number,
    private readonly onReduce: (r: Reduction) => void,
    private readonly onRescale: () => void,
    private readonly onError: (message: string) => void,
  ) {}

  /** 描画で失敗したら止めて知らせる（シェーダーが通らない端末など） */
  private draw(now: number): boolean {
    try {
      this.renderer.frame(now, this.epoch());
      return true;
    } catch (e) {
      this.running = false;
      this.caf(this.handle);
      this.onError(e instanceof Error ? e.message : String(e));
      return false;
    }
  }

  private params: RenderParams | null = null;

  setParams(p: RenderParams): void {
    this.params = p;
    this.renderer.setParams(p);
    this.resetMeasure(this.now() + 2000);
  }

  private resetMeasure(quietUntil: number): void {
    this.sumInterval = 0;
    this.count = 0;
    this.windowStart = this.now();
    this.lastTick = null;
    this.quietUntil = quietUntil;
  }

  setRunning(on: boolean): void {
    if (on === this.running) return;
    this.running = on;
    if (on) {
      this.resetMeasure(this.now() + 2000);
      this.handle = this.raf(this.tick);
    } else this.caf(this.handle);
  }

  private tick = (): void => {
    if (!this.running) return;
    const now = this.now();
    const p = this.params;
    if (!p || p.id === 'none') {
      // 何も描かない種類は1回消したら止める
      this.draw(now);
      this.running = false;
      return;
    }
    this.handle = this.raf(this.tick);
    if (this.lastTick !== null && now >= this.quietUntil) {
      this.sumInterval += now - this.lastTick;
      this.count++;
    }
    this.lastTick = now;
    if (p.lowPower && now - this.lastDraw < 1000 / 30 - 2) return;
    this.lastDraw = now;
    if (this.draw(now)) this.checkLoad(now, p);
  };

  private checkLoad(now: number, p: RenderParams): void {
    if (now - this.windowStart < WINDOW_MS || this.count < 10) return;
    const avg = this.sumInterval / this.count;
    const limit = p.lowPower ? 1000 / 30 + SLOW_MS - 1000 / 60 : SLOW_MS;
    if (avg > limit) {
      if (p.id !== 'none' && effectById(p.id).kind === 'points' && p.particles > 5000) {
        const to = p.particles > 20000 ? 20000 : 5000;
        this.onReduce({ what: 'particles', from: p.particles, to });
        this.setParams({ ...p, particles: to });
      } else if (this.scale > 1) {
        const from = this.scale;
        this.scale = 1;
        this.onRescale();
        this.onReduce({ what: 'resolution', from, to: 1 });
      }
    }
    this.resetMeasure(now + 1000);
  }
}
