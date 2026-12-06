import { defineConfig } from 'vitest/config';

// Runs only the *.verify.ts tools (the golden dump); the default config never picks them up.
export default defineConfig({
  resolve: { tsconfigPaths: true },
  test: { include: ['src/**/*.verify.ts'], testTimeout: 600_000 },
});
