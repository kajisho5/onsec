import { L, LANG } from './i18n';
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
import { NativeFloat } from './float/nativeFloat';
import { inApp, timeUrl } from './env';
import { NativeOrientation, orientationLabel } from './orientation';
import { watchBattery } from './battery';
import { TimeService } from './time';
import { keepScreenOn } from './wakeLock';

// 画面の言葉は端末の言語で決まる（日本語以外は英語）。読み上げの言語もそろえる
document.documentElement.lang = LANG;

const time = new TimeService(timeUrl());
let appearance: Appearance = loadAppearance();

const app = document.getElementById('app')!;
const stage = document.createElement('main');
stage.className = 'stage';
app.append(stage);
// iPhone の Safari は viewport の user-scalable を無視するため、2本指の拡大（gesture 系イベント）をここで止める
for (const type of ['gesturestart', 'gesturechange', 'gestureend']) {
  document.addEventListener(type, (e) => e.preventDefault(), { passive: false });
}
const view = new ClockView(window, stage, time, { compact: false });
// 電池の残量（iPhone はアプリの中だけ。読めない端末では出さない）
watchBattery(window, (r) => view.setBattery(r));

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

// 右上の操作ボタン。ふだんは時計だけを出し、タップ（PC はマウスを動かす）したときだけ出す
const tools = document.createElement('div');
tools.className = 'tools';
const btn = (label: string, cls: string) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `btn ${cls}`;
  b.textContent = label;
  return b;
};
const floatBtn = btn(L('フロート表示', 'Float'), 'with-icon float-btn');
const lookBtn = btn(L('見た目', 'Appearance'), 'look-btn');
// フロート表示：iPhone アプリの中は本体のピクチャ・イン・ピクチャ（アプリ側が描く）。
// ブラウザでは PC だけ（指で触る端末のブラウザでは、裏に回すと小窓の時計が止まるおそれがあるため出さない）
const nativeFloat = NativeFloat.find(window);
const touchOnly = window.matchMedia('(pointer: coarse)').matches;
if (nativeFloat || (floatSupported() && !touchOnly)) tools.append(floatBtn);
const sendNativeFloat = () => {
  nativeFloat?.update(() => time.floatSnapshot(), appearance).catch((e) => console.warn('小窓に時刻を渡せませんでした:', e));
};
tools.append(lookBtn);
stage.append(tools);

// 画面の向き（iPhone アプリの中だけ）。「見た目」の横に「縦にする／横にする」を出す
const orientation = NativeOrientation.find(window);
if (orientation) {
  const orientBtn = btn('', 'orient-btn');
  orientation
    .get()
    .then((now) => {
      orientBtn.textContent = orientationLabel(now);
      orientBtn.dataset.now = now;
      tools.insertBefore(orientBtn, lookBtn);
    })
    .catch((e) => console.warn('画面の向きを読めませんでした。向きのボタンは出しません:', e));
  orientBtn.addEventListener('click', async () => {
    orientBtn.disabled = true;
    try {
      const now = await orientation.set(orientBtn.dataset.now === 'portrait' ? 'landscape' : 'portrait');
      orientBtn.textContent = orientationLabel(now);
      orientBtn.dataset.now = now;
    } catch (e) {
      console.warn(e);
      showNote(L('画面の向きを変えられませんでした', 'Could not change the orientation'));
    } finally {
      orientBtn.disabled = false;
    }
  });
}

let idle: ReturnType<typeof setTimeout> | undefined;
const hideSoon = () => {
  clearTimeout(idle);
  idle = setTimeout(() => {
    if (panel.root.hidden) document.body.classList.add('idle');
  }, 4000);
};
const wake = () => {
  document.body.classList.remove('idle');
  hideSoon();
};
document.body.classList.add('idle');
// 指：時計をタップすると出し、出ているときにもう一度タップすると隠す
stage.addEventListener('click', (e) => {
  if ((e.target as Element).closest('button, .panel')) return;
  if (document.body.classList.contains('idle')) wake();
  else if (panel.root.hidden) {
    clearTimeout(idle);
    document.body.classList.add('idle');
  }
});
// PC：マウスを動かすかキーを押すと出す
const canHover = window.matchMedia('(hover: hover)').matches;
window.addEventListener('pointermove', (e) => canHover && e.pointerType === 'mouse' && wake(), { passive: true });
window.addEventListener('keydown', wake, { passive: true });
// ボタンを触っている間は隠さない
tools.addEventListener('pointerdown', hideSoon, { passive: true });

const apply = async (a: Appearance) => {
  await applyAppearance(window, a);
  view.setTransition(a.transition);
  view.setLook(a);
  fx?.set(a, true);
  await view.remeasure(fontFamily(a.font), a.weight);
  await float.setAppearance(a);
  sendNativeFloat();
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
    hideSoon();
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
  if (nativeFloat) {
    floatBtn.disabled = true;
    nativeFloat
      .toggle(() => time.floatSnapshot(), appearance)
      .catch((e) => {
        console.warn(e);
        alert(L(`フロート表示を開けませんでした（${e instanceof Error ? e.message : String(e)}）`, `Could not open the floating window (${e instanceof Error ? e.message : String(e)})`));
      })
      .finally(() => (floatBtn.disabled = false));
    return;
  }
  float.toggle().catch((e) => {
    console.warn(e);
    alert(L('フロート表示を開けませんでした。ブラウザの設定で小窓（ピクチャー・イン・ピクチャー）が許可されているか確かめてください', 'Could not open the floating window. Check that Picture-in-Picture is allowed in your browser settings.'));
  });
});
window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && !panel.root.hidden) {
    panel.close();
    document.body.classList.remove('panel-open');
    hideSoon();
  }
});

time.onChange(() => {
  view.renderStatus();
  float.renderStatus();
  sendNativeFloat();
});
time.start();
keepScreenOn();
void apply(appearance);
// アプリの中は画面のファイルを同梱しているので、端末への保存（Service Worker）は使わない
if (!inApp()) registerSW({ immediate: true });
