import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';
import { pageMeta } from './web/meta';

export default defineConfig({
  root: 'web',
  build: {
    outDir: '../dist',
    emptyOutDir: true,
    target: 'es2022',
    // 時計（/）のほかに、紹介・プライバシーポリシー・サポート・「見つかりません」のページ（日本語と英語）
    rollupOptions: {
      input: Object.fromEntries(
        ['index.html', 'about/index.html', 'privacy/index.html', 'support/index.html', 'en/about/index.html', 'en/privacy/index.html', 'en/support/index.html', '404.html', 'en/404.html'].map(
          (f) => [f.replace(/\/?index\.html$|\.html$/, '') || 'clock', fileURLToPath(new URL(`web/${f}`, import.meta.url))],
        ),
      ),
    },
  },
  server: { proxy: { '/api': 'http://localhost:8787' } },
  plugins: [
    pageMeta(),
    VitePWA({
      registerType: 'autoUpdate',
      manifest: {
        name: 'onsec',
        short_name: 'onsec',
        description: '現場オペレーター向けの、ネットで合わせた正確な日本時間の時計',
        lang: 'ja',
        start_url: '/',
        display: 'standalone',
        orientation: 'any',
        background_color: '#0B0C0D',
        theme_color: '#0B0C0D',
        icons: [
          { src: '/icon-192.png', sizes: '192x192', type: 'image/png' },
          { src: '/icon-512.png', sizes: '512x512', type: 'image/png' },
          { src: '/icon-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        // 保存してある時計を出すのは / を開いたときだけ。時刻の問い合わせは絶対に保存せず、無いアドレスは「見つかりません」を出す
        navigateFallbackAllowlist: [/^\/(\?|$)/],
        // 書体の使用許可の文（約200KB）・共有用の画像・「見つかりません」は電波のない所で要らないので、端末に先に保存しない
        globIgnores: ['licenses/**', 'og/**', 'robots.txt', '404.html', 'en/404.html'],
        globPatterns: ['**/*.{js,css,html,svg,png,txt}', 'assets/inter-*.woff2', 'assets/jetbrains-mono-*.woff2', 'assets/DSEG7*.woff2'],
        // 日本語書体は文字の範囲ごとに分かれて数が多いので、使った分だけ保存する
        runtimeCaching: [
          {
            urlPattern: ({ url }) => url.pathname.startsWith('/assets/') && url.pathname.endsWith('.woff2'),
            handler: 'CacheFirst',
            options: { cacheName: 'fonts', expiration: { maxEntries: 300 } },
          },
          {
            // 実物風の文字盤の画像。選んだときに読み、一度読めば電波がなくても使える
            urlPattern: ({ url }) => url.pathname.startsWith('/faces/') && url.pathname.endsWith('.webp'),
            handler: 'CacheFirst',
            options: { cacheName: 'faces', expiration: { maxEntries: 60 } },
          },
        ],
      },
    }),
  ],
});
