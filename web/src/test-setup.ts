// テストは日本語の画面で動かす（言葉の組のうち日本語が出る）
Object.defineProperty(globalThis.navigator, 'languages', { value: ['ja-JP'], configurable: true });
Object.defineProperty(globalThis.navigator, 'language', { value: 'ja-JP', configurable: true });
