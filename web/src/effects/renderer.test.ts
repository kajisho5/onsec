import { describe, expect, it } from 'vitest';
import { EffectRenderer, type RenderParams } from './renderer';

/** シェーダーの準備がいつも失敗する、作り物の WebGL2。lost で「文脈が失われた」状態にする */
function fakeCanvas(lost: { value: boolean }) {
  const gl = {
    VERTEX_SHADER: 1,
    FRAGMENT_SHADER: 2,
    COMPILE_STATUS: 3,
    LINK_STATUS: 4,
    COLOR_BUFFER_BIT: 5,
    DEPTH_TEST: 6,
    ONE: 7,
    ONE_MINUS_SRC_ALPHA: 8,
    drawingBufferWidth: 10,
    drawingBufferHeight: 10,
    isContextLost: () => lost.value,
    createVertexArray: () => ({}),
    bindVertexArray: () => {},
    disable: () => {},
    blendFunc: () => {},
    viewport: () => {},
    clearColor: () => {},
    clear: () => {},
    createShader: () => ({}),
    shaderSource: () => {},
    compileShader: () => {},
    getShaderParameter: () => false,
    getShaderInfoLog: () => (lost.value ? null : 'ERROR: 0:1: syntax error'),
    createProgram: () => ({}),
    attachShader: () => {},
    linkProgram: () => {},
    getProgramParameter: () => false,
    getProgramInfoLog: () => null,
  };
  return { addEventListener: () => {}, getContext: () => gl } as unknown as HTMLCanvasElement;
}

const params: RenderParams = {
  id: 'bokeh',
  strength: 0.5,
  speed: 1,
  particles: 20000,
  color: [1, 1, 1],
  syncToSecond: false,
  lowPower: false,
};

describe('EffectRenderer', () => {
  it('文脈が失われている間は、準備に失敗しても止めずに待つ', () => {
    const lost = { value: true };
    const r = new EffectRenderer(fakeCanvas(lost));
    r.setParams(params);
    expect(() => r.frame(0, 0)).not.toThrow();
    // 文脈は失われたまま、準備の途中で気づく場合
    lost.value = false;
    const r2 = new EffectRenderer(fakeCanvas(lost));
    r2.setParams(params);
    const gl = (r2 as unknown as { gl: { isContextLost: () => boolean } }).gl;
    let calls = 0;
    gl.isContextLost = () => calls++ > 0; // frame の最初の確認では生きていて、準備の失敗の後に失われていると分かる
    expect(() => r2.frame(0, 0)).not.toThrow();
  });

  it('文脈が生きているのに準備に失敗したときは、失敗として知らせる', () => {
    const r = new EffectRenderer(fakeCanvas({ value: false }));
    r.setParams(params);
    expect(() => r.frame(0, 0)).toThrow(/シェーダーの準備に失敗しました（bokeh）: ERROR/);
  });
});
