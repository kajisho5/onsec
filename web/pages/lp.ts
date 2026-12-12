// 紹介ページ（LP）の時計。アプリと同じ時刻合わせ（web/src/time.ts）で本当に動かす。
import '@fontsource-variable/inter';
import '@fontsource-variable/noto-sans-jp';
import './pages.css';
import { hms, pad2, toJst } from '../src/clock/format';
import { timeUrl } from '../src/env';
import { TimeService } from '../src/time';

const en = document.documentElement.lang === 'en';
const face = document.querySelector<HTMLElement>('[data-clock]');
const status = document.querySelector<HTMLElement>('[data-status]');
const date = document.querySelector<HTMLElement>('[data-date]');

if (face && status && date) {
  const time = new TimeService(timeUrl());
  const WEEK_EN = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const WEEK_JA = ['日', '月', '火', '水', '木', '金', '土'];

  const ms = (n: number) => Math.max(1, Math.round(n));
  const renderStatus = () => {
    const s = time.status();
    status.dataset.kind = s.kind === 'synced' ? 'ok' : s.kind === 'first' ? 'wait' : s.kind === 'unsynced' ? 'stop' : 'warn';
    switch (s.kind) {
      case 'first':
        status.textContent = en ? 'Checking with the time server…' : '時刻サーバーに問い合わせ中';
        break;
      case 'unsynced':
        status.textContent = en
          ? 'Cannot reach the time server. Showing this device’s clock.'
          : '時刻サーバーに届きません。この端末の時計を表示しています';
        break;
      case 'synced':
        status.textContent = en ? `Synced with the time server  ±${ms(s.errorMs)} ms` : `時刻サーバーと同期済み　誤差 ±${ms(s.errorMs)}ミリ秒`;
        break;
      case 'stale':
        status.textContent = en ? `Connection is slow  ±${ms(s.errorMs)} ms` : `回線が遅いため誤差が大きめ　±${ms(s.errorMs)}ミリ秒`;
        break;
    }
  };

  let last = '';
  const tick = () => {
    const p = toJst(time.now());
    const text = hms(p);
    if (text !== last) {
      last = text;
      face.innerHTML = text.replace(/:/g, '<i>:</i>');
      face.setAttribute('aria-label', en ? `Japan time ${text}` : `日本時間 ${p.h}時${p.mi}分${p.s}秒`);
      date.textContent = en
        ? `${WEEK_EN[new Date(Date.UTC(p.y, p.mo - 1, p.d)).getUTCDay()]}, ${p.y}-${pad2(p.mo)}-${pad2(p.d)}  JST`
        : `${p.y}年${p.mo}月${p.d}日（${WEEK_JA[new Date(Date.UTC(p.y, p.mo - 1, p.d)).getUTCDay()]}）日本時間`;
    }
    requestAnimationFrame(tick);
  };
  time.onChange(renderStatus);
  setInterval(renderStatus, 1000);
  renderStatus();
  time.start();
  requestAnimationFrame(tick);
}
