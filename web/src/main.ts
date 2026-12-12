import '@fontsource-variable/inter';
import '@fontsource-variable/jetbrains-mono';
import '@fontsource-variable/noto-sans-jp';
import './fonts.css';
import './styles.css';
import { registerSW } from 'virtual:pwa-register';
import { type Appearance, fontFamily } from './appearance/appearance';
import { applyAppearance } from './appearance/apply';
import { AppearancePanel } from './appearance/panel';
import { SLOT_COUNT, collectGarbage, loadAppearance, loadSlot, saveAppearance } from './appearance/store';
import { ClockView } from './clock/clockView';
import { EffectHost, webgl2Supported } from './effects/host';
import { FloatController, floatSupported } from './float/float';
import { TimeService } from './time';
import { keepScreenOn } from './wakeLock';

const time = new TimeService();
let appearance: Appearance = loadAppearance();

const app = document.getElementById('app')!;
const stage = document.createElement('main');
stage.className = 'stage';
app.append(stage);
const view = new ClockView(window, stage, time, { compact: false });

// 背景エフェクト。重くて軽くしたときなどは、画面の下に短く知らせる
const note = document.createElement('div');
note.className = 'fx-note';
note.setAttribute('role', 'status');
note.hidden = true;
stage.append(note);
let noteTimer: ReturnType<typeof setTimeout> | undefined;
const showNote = (text: string) => {
  note.textContent = text;
  note.hidden = false;
  clearTimeout(noteTimer);
  noteTimer = setTimeout(() => (note.hidden = true), 8000);
};
const fx = webgl2Supported() ? new EffectHost(window, stage, time, showNote) : null;
const float = new FloatController(time, appearance);

// 右上の操作ボタン（しばらく触らないと消える）
const tools = document.createElement('div');
tools.className = 'tools';
const btn = (label: string, cls: string) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `btn ${cls}`;
  b.textContent = label;
  return b;
};
const floatBtn = btn('フロート表示', 'with-icon float-btn');
const lookBtn = btn('見た目', 'look-btn');
if (floatSupported()) tools.append(floatBtn);
tools.append(lookBtn);
stage.append(tools);

let idle: ReturnType<typeof setTimeout> | undefined;
const wake = () => {
  document.body.classList.remove('idle');
  clearTimeout(idle);
  idle = setTimeout(() => {
    if (panel.root.hidden) document.body.classList.add('idle');
  }, 4000);
};
for (const ev of ['pointermove', 'pointerdown', 'keydown'] as const) window.addEventListener(ev, wake, { passive: true });
wake();

const apply = async (a: Appearance) => {
  await applyAppearance(window, a);
  view.setTransition(a.transition);
  fx?.set(a, true);
  await view.remeasure(fontFamily(a.font), a.weight);
  await float.setAppearance(a);
};

const panel = new AppearancePanel(
  appearance,
  (a) => {
    appearance = a;
    saveAppearance(a);
    void apply(a);
    const slots = Array.from({ length: SLOT_COUNT }, (_, i) => loadSlot(i)).filter((x): x is Appearance => x !== null);
    collectGarbage([a, ...slots]).catch((e) => console.warn('使わないファイルの片付けに失敗しました:', e));
  },
  () => {
    panel.close();
    document.body.classList.remove('panel-open');
    lookBtn.focus();
  },
  { webgl2: fx !== null, floatEffects: fx !== null && 'documentPictureInPicture' in window },
);
app.append(panel.root);
lookBtn.addEventListener('click', () => {
  panel.set(appearance);
  panel.open();
  document.body.classList.add('panel-open');
});
floatBtn.addEventListener('click', () => {
  float.toggle().catch((e) => {
    console.warn(e);
    alert('フロート表示を開けませんでした。ブラウザの設定で小窓（ピクチャー・イン・ピクチャー）が許可されているか確かめてください');
  });
});
window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && !panel.root.hidden) {
    panel.close();
    document.body.classList.remove('panel-open');
  }
});

time.onChange(() => {
  view.renderStatus();
  float.renderStatus();
});
time.start();
keepScreenOn();
void apply(appearance);
registerSW({ immediate: true });
