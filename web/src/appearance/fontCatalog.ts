import { L } from '../i18n';
// 同梱する書体の一覧（docs/design/v4/fonts.json から作った。すべて SIL Open Font License 1.1）
// 数字と記号だけを表示するので、各書体の latin の部分だけを使う。preloaded 以外は選んだときにだけ読み込む。
import f0 from '@fontsource-variable/ibm-plex-sans/files/ibm-plex-sans-latin-wght-normal.woff2?url';
import f1 from '@fontsource-variable/manrope/files/manrope-latin-wght-normal.woff2?url';
import f2 from '@fontsource-variable/space-grotesk/files/space-grotesk-latin-wght-normal.woff2?url';
import f3 from '@fontsource-variable/outfit/files/outfit-latin-wght-normal.woff2?url';
import f4 from '@fontsource-variable/sora/files/sora-latin-wght-normal.woff2?url';
import f5 from '@fontsource-variable/archivo/files/archivo-latin-wght-normal.woff2?url';
import f6 from '@fontsource-variable/rubik/files/rubik-latin-wght-normal.woff2?url';
import f7 from '@fontsource-variable/roboto-flex/files/roboto-flex-latin-wght-normal.woff2?url';
import f8 from '@fontsource-variable/oswald/files/oswald-latin-wght-normal.woff2?url';
import f9 from '@fontsource/bebas-neue/files/bebas-neue-latin-400-normal.woff2?url';
import f10 from '@fontsource/anton/files/anton-latin-400-normal.woff2?url';
import f11 from '@fontsource-variable/big-shoulders-display/files/big-shoulders-display-latin-wght-normal.woff2?url';
import f12 from '@fontsource-variable/teko/files/teko-latin-wght-normal.woff2?url';
import f13 from '@fontsource-variable/saira/files/saira-latin-wght-normal.woff2?url';
import f14 from '@fontsource/rajdhani/files/rajdhani-latin-300-normal.woff2?url';
import f15 from '@fontsource/rajdhani/files/rajdhani-latin-400-normal.woff2?url';
import f16 from '@fontsource/rajdhani/files/rajdhani-latin-500-normal.woff2?url';
import f17 from '@fontsource/rajdhani/files/rajdhani-latin-600-normal.woff2?url';
import f18 from '@fontsource/rajdhani/files/rajdhani-latin-700-normal.woff2?url';
import f19 from '@fontsource-variable/orbitron/files/orbitron-latin-wght-normal.woff2?url';
import f20 from '@fontsource/michroma/files/michroma-latin-400-normal.woff2?url';
import f21 from '@fontsource/audiowide/files/audiowide-latin-400-normal.woff2?url';
import f22 from '@fontsource/chakra-petch/files/chakra-petch-latin-300-normal.woff2?url';
import f23 from '@fontsource/chakra-petch/files/chakra-petch-latin-400-normal.woff2?url';
import f24 from '@fontsource/chakra-petch/files/chakra-petch-latin-500-normal.woff2?url';
import f25 from '@fontsource/chakra-petch/files/chakra-petch-latin-600-normal.woff2?url';
import f26 from '@fontsource/chakra-petch/files/chakra-petch-latin-700-normal.woff2?url';
import f27 from '@fontsource-variable/exo-2/files/exo-2-latin-wght-normal.woff2?url';
import f28 from '@fontsource-variable/unbounded/files/unbounded-latin-wght-normal.woff2?url';
import f29 from '@fontsource/space-mono/files/space-mono-latin-400-normal.woff2?url';
import f30 from '@fontsource/space-mono/files/space-mono-latin-700-normal.woff2?url';
import f31 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-100-normal.woff2?url';
import f32 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-200-normal.woff2?url';
import f33 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-300-normal.woff2?url';
import f34 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-400-normal.woff2?url';
import f35 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-500-normal.woff2?url';
import f36 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-600-normal.woff2?url';
import f37 from '@fontsource/ibm-plex-mono/files/ibm-plex-mono-latin-700-normal.woff2?url';
import f38 from '@fontsource-variable/fira-code/files/fira-code-latin-wght-normal.woff2?url';
import f39 from '@fontsource-variable/roboto-mono/files/roboto-mono-latin-wght-normal.woff2?url';
import f40 from '@fontsource-variable/red-hat-mono/files/red-hat-mono-latin-wght-normal.woff2?url';
import f41 from '@fontsource/share-tech-mono/files/share-tech-mono-latin-400-normal.woff2?url';
import f42 from '@fontsource-variable/playfair-display/files/playfair-display-latin-wght-normal.woff2?url';
import f43 from '@fontsource/dm-serif-display/files/dm-serif-display-latin-400-normal.woff2?url';
import f44 from '@fontsource-variable/fraunces/files/fraunces-latin-wght-normal.woff2?url';
import f45 from '@fontsource/instrument-serif/files/instrument-serif-latin-400-normal.woff2?url';
import f46 from '@fontsource-variable/bodoni-moda/files/bodoni-moda-latin-wght-normal.woff2?url';
import f47 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-100-normal.woff2?url';
import f48 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-300-normal.woff2?url';
import f49 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-400-normal.woff2?url';
import f50 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-500-normal.woff2?url';
import f51 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-700-normal.woff2?url';
import f52 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-800-normal.woff2?url';
import f53 from '@fontsource/m-plus-rounded-1c/files/m-plus-rounded-1c-latin-900-normal.woff2?url';
import f54 from '@fontsource-variable/nunito/files/nunito-latin-wght-normal.woff2?url';
import f55 from '@fontsource-variable/quicksand/files/quicksand-latin-wght-normal.woff2?url';
import f56 from '@fontsource-variable/comfortaa/files/comfortaa-latin-wght-normal.woff2?url';
import f57 from 'dseg/fonts/DSEG7-Modern/DSEG7Modern-Light.woff2?url';
import f58 from 'dseg/fonts/DSEG7-Modern/DSEG7Modern-Regular.woff2?url';
import f59 from 'dseg/fonts/DSEG7-Modern/DSEG7Modern-Bold.woff2?url';
import f60 from 'dseg/fonts/DSEG14-Classic/DSEG14Classic-Light.woff2?url';
import f61 from 'dseg/fonts/DSEG14-Classic/DSEG14Classic-Regular.woff2?url';
import f62 from 'dseg/fonts/DSEG14-Classic/DSEG14Classic-Bold.woff2?url';
import f63 from '@fontsource/vt323/files/vt323-latin-400-normal.woff2?url';
import f64 from '@fontsource/silkscreen/files/silkscreen-latin-400-normal.woff2?url';
import f65 from '@fontsource/silkscreen/files/silkscreen-latin-700-normal.woff2?url';
import f66 from '@fontsource/press-start-2p/files/press-start-2p-latin-400-normal.woff2?url';
import f67 from '@fontsource/dotgothic16/files/dotgothic16-latin-400-normal.woff2?url';
import f68 from '@fontsource/major-mono-display/files/major-mono-display-latin-400-normal.woff2?url';

export const FONT_CATS = ['標準', '細長い', '近未来', '等幅', '明朝・セリフ', '丸い', 'ドット・7セグ'] as const;
export type FontCat = (typeof FONT_CATS)[number];
const CAT_EN: Record<FontCat, string> = {
  標準: 'Standard', 細長い: 'Condensed', 近未来: 'Futuristic', 等幅: 'Monospace',
  '明朝・セリフ': 'Serif', 丸い: 'Rounded', 'ドット・7セグ': 'Dot / 7-seg',
};
/** 書体の種類の表示名（id は日本語のまま保存に使う） */
export function fontCatLabel(c: FontCat): string {
  return L(c, CAT_EN[c]);
}
export type FontFaceSrc = { weight: string; url: string };
export type FontDef =
  | { id: string; label: string; cat: FontCat; preloaded: true }
  | { id: string; label: string; cat: FontCat; faces: FontFaceSrc[]; preloaded?: undefined };

export const FONTS: readonly FontDef[] = [
  { id: 'Inter', label: 'Inter', cat: '標準', preloaded: true },
  { id: 'IBM Plex Sans', label: 'IBM Plex Sans', cat: '標準', faces: [{ weight: '100 700', url: f0 }] },
  { id: 'Manrope', label: 'Manrope', cat: '標準', faces: [{ weight: '200 800', url: f1 }] },
  { id: 'Space Grotesk', label: 'Space Grotesk', cat: '標準', faces: [{ weight: '300 700', url: f2 }] },
  { id: 'Outfit', label: 'Outfit', cat: '標準', faces: [{ weight: '100 900', url: f3 }] },
  { id: 'Sora', label: 'Sora', cat: '標準', faces: [{ weight: '100 800', url: f4 }] },
  { id: 'Archivo', label: 'Archivo', cat: '標準', faces: [{ weight: '100 900', url: f5 }] },
  { id: 'Rubik', label: 'Rubik', cat: '標準', faces: [{ weight: '300 900', url: f6 }] },
  { id: 'Roboto Flex', label: 'Roboto Flex', cat: '標準', faces: [{ weight: '100 1000', url: f7 }] },
  { id: 'Noto Sans JP', label: 'Noto Sans JP', cat: '標準', preloaded: true },
  { id: 'Oswald', label: 'Oswald', cat: '細長い', faces: [{ weight: '200 700', url: f8 }] },
  { id: 'Bebas Neue', label: 'Bebas Neue', cat: '細長い', faces: [{ weight: '400', url: f9 }] },
  { id: 'Anton', label: 'Anton', cat: '細長い', faces: [{ weight: '400', url: f10 }] },
  { id: 'Big Shoulders Display', label: 'Big Shoulders Display', cat: '細長い', faces: [{ weight: '100 900', url: f11 }] },
  { id: 'Teko', label: 'Teko', cat: '細長い', faces: [{ weight: '300 700', url: f12 }] },
  { id: 'Saira', label: 'Saira', cat: '細長い', faces: [{ weight: '100 900', url: f13 }] },
  { id: 'Rajdhani', label: 'Rajdhani', cat: '細長い', faces: [{ weight: '300', url: f14 }, { weight: '400', url: f15 }, { weight: '500', url: f16 }, { weight: '600', url: f17 }, { weight: '700', url: f18 }] },
  { id: 'Orbitron', label: 'Orbitron', cat: '近未来', faces: [{ weight: '400 900', url: f19 }] },
  { id: 'Michroma', label: 'Michroma', cat: '近未来', faces: [{ weight: '400', url: f20 }] },
  { id: 'Audiowide', label: 'Audiowide', cat: '近未来', faces: [{ weight: '400', url: f21 }] },
  { id: 'Chakra Petch', label: 'Chakra Petch', cat: '近未来', faces: [{ weight: '300', url: f22 }, { weight: '400', url: f23 }, { weight: '500', url: f24 }, { weight: '600', url: f25 }, { weight: '700', url: f26 }] },
  { id: 'Exo 2', label: 'Exo 2', cat: '近未来', faces: [{ weight: '100 900', url: f27 }] },
  { id: 'Unbounded', label: 'Unbounded', cat: '近未来', faces: [{ weight: '200 900', url: f28 }] },
  { id: 'JetBrains Mono', label: 'JetBrains Mono', cat: '等幅', preloaded: true },
  { id: 'Space Mono', label: 'Space Mono', cat: '等幅', faces: [{ weight: '400', url: f29 }, { weight: '700', url: f30 }] },
  { id: 'IBM Plex Mono', label: 'IBM Plex Mono', cat: '等幅', faces: [{ weight: '100', url: f31 }, { weight: '200', url: f32 }, { weight: '300', url: f33 }, { weight: '400', url: f34 }, { weight: '500', url: f35 }, { weight: '600', url: f36 }, { weight: '700', url: f37 }] },
  { id: 'Fira Code', label: 'Fira Code', cat: '等幅', faces: [{ weight: '300 700', url: f38 }] },
  { id: 'Roboto Mono', label: 'Roboto Mono', cat: '等幅', faces: [{ weight: '100 700', url: f39 }] },
  { id: 'Red Hat Mono', label: 'Red Hat Mono', cat: '等幅', faces: [{ weight: '300 700', url: f40 }] },
  { id: 'Share Tech Mono', label: 'Share Tech Mono', cat: '等幅', faces: [{ weight: '400', url: f41 }] },
  { id: 'Playfair Display', label: 'Playfair Display', cat: '明朝・セリフ', faces: [{ weight: '400 900', url: f42 }] },
  { id: 'DM Serif Display', label: 'DM Serif Display', cat: '明朝・セリフ', faces: [{ weight: '400', url: f43 }] },
  { id: 'Fraunces', label: 'Fraunces', cat: '明朝・セリフ', faces: [{ weight: '100 900', url: f44 }] },
  { id: 'Instrument Serif', label: 'Instrument Serif', cat: '明朝・セリフ', faces: [{ weight: '400', url: f45 }] },
  { id: 'Bodoni Moda', label: 'Bodoni Moda', cat: '明朝・セリフ', faces: [{ weight: '400 900', url: f46 }] },
  { id: 'M PLUS Rounded 1c', label: 'M PLUS Rounded 1c', cat: '丸い', faces: [{ weight: '100', url: f47 }, { weight: '300', url: f48 }, { weight: '400', url: f49 }, { weight: '500', url: f50 }, { weight: '700', url: f51 }, { weight: '800', url: f52 }, { weight: '900', url: f53 }] },
  { id: 'Nunito', label: 'Nunito', cat: '丸い', faces: [{ weight: '200 1000', url: f54 }] },
  { id: 'Quicksand', label: 'Quicksand', cat: '丸い', faces: [{ weight: '300 700', url: f55 }] },
  { id: 'Comfortaa', label: 'Comfortaa', cat: '丸い', faces: [{ weight: '300 700', url: f56 }] },
  { id: 'DSEG7', label: 'DSEG7 Classic', cat: 'ドット・7セグ', preloaded: true },
  { id: 'DSEG7 Modern', label: 'DSEG7 Modern', cat: 'ドット・7セグ', faces: [{ weight: '300', url: f57 }, { weight: '400', url: f58 }, { weight: '700', url: f59 }] },
  { id: 'DSEG14 Classic', label: 'DSEG14 Classic', cat: 'ドット・7セグ', faces: [{ weight: '300', url: f60 }, { weight: '400', url: f61 }, { weight: '700', url: f62 }] },
  { id: 'VT323', label: 'VT323', cat: 'ドット・7セグ', faces: [{ weight: '400', url: f63 }] },
  { id: 'Silkscreen', label: 'Silkscreen', cat: 'ドット・7セグ', faces: [{ weight: '400', url: f64 }, { weight: '700', url: f65 }] },
  { id: 'Press Start 2P', label: 'Press Start 2P', cat: 'ドット・7セグ', faces: [{ weight: '400', url: f66 }] },
  { id: 'DotGothic16', label: 'DotGothic16', cat: 'ドット・7セグ', faces: [{ weight: '400', url: f67 }] },
  { id: 'Major Mono Display', label: 'Major Mono Display', cat: 'ドット・7セグ', faces: [{ weight: '400', url: f68 }] },
];
