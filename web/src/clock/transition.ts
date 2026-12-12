// 数字の切り替わり方。正しい秒が変わった最初のコマで動き始め、120ミリ秒で止まる。
// 動かすのは transform と opacity だけ（「ぼかし」だけ filter も使う）。変わった桁だけ動かす。
import type { Transition } from '../appearance/appearance';

export const TRANSITION_MS = 120;
const EASE = 'cubic-bezier(.215,.61,.355,1)'; // 動き始めが速く、最後にゆっくり止まる

type Cell = { cur: HTMLElement; old: HTMLElement; anims: Animation[] };

export function animateDigit(c: Cell, prev: string, tr: Transition): void {
  for (const a of c.anims) a.cancel();
  c.anims = [];
  if (tr === 'instant') return;
  const opt: KeyframeAnimationOptions = { duration: TRANSITION_MS, easing: EASE };
  const run = (e: HTMLElement, k: Keyframe[], o: KeyframeAnimationOptions = opt) => c.anims.push(e.animate(k, o));
  c.old.textContent = prev;
  switch (tr) {
    case 'fade':
      run(c.old, [{ opacity: 1 }, { opacity: 0 }]);
      run(c.cur, [{ opacity: 0 }, { opacity: 1 }]);
      break;
    case 'slide':
      // 動く幅を文字の高さの6割にし、古い数字は途中で消す（切れ端が残らないように）
      run(c.old, [
        { transform: 'translateY(0)', opacity: 1 },
        { transform: 'translateY(-30%)', opacity: 0, offset: 0.5 },
        { transform: 'translateY(-60%)', opacity: 0 },
      ]);
      run(c.cur, [
        { transform: 'translateY(60%)', opacity: 0 },
        { transform: 'translateY(0)', opacity: 1 },
      ]);
      break;
    case 'roll': {
      const lin = { duration: TRANSITION_MS, easing: 'linear' };
      run(c.old, [{ transform: 'scaleY(1)', opacity: 1 }, { transform: 'scaleY(0)', opacity: 1, offset: 0.5 }, { transform: 'scaleY(0)', opacity: 0 }], lin);
      run(c.cur, [{ transform: 'scaleY(0)' }, { transform: 'scaleY(0)', offset: 0.5 }, { transform: 'scaleY(1)' }], lin);
      break;
    }
    case 'blur':
      run(c.cur, [
        { filter: 'blur(0.08em)', opacity: 0.3 },
        { filter: 'blur(0)', opacity: 1 },
      ]);
      break;
  }
}
