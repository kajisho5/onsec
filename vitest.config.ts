import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: { include: ['web/src/**/*.test.ts', 'worker/src/**/*.test.ts'], setupFiles: ['web/src/test-setup.ts'] },
});
