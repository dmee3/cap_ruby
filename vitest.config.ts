import { defineConfig } from 'vitest/config'
import react from '@vitejs/plugin-react'
import path from 'path'

// Vitest won't replace a global Node already defines, so Node's own localStorage
// (undefined without --localstorage-file) would hide happy-dom's. Older Nodes
// refuse to start when given a flag they don't know.
const disableNodeWebStorage = '--no-experimental-webstorage'
const execArgv = process.allowedNodeEnvironmentFlags.has(disableNodeWebStorage)
  ? [disableNodeWebStorage]
  : []

export default defineConfig({
  plugins: [react()],
  test: {
    globals: true,
    environment: 'happy-dom',
    execArgv,
    setupFiles: './test/setup.ts',
    include: ['app/javascript/**/*.{test,spec}.{ts,tsx}'],
    coverage: {
      provider: 'v8',
      reporter: ['text', 'json', 'html'],
      include: ['app/javascript/**/*.{ts,tsx}'],
      exclude: [
        'app/javascript/**/*.{test,spec}.{ts,tsx}',
        'app/javascript/entrypoints/**/*',
      ]
    }
  },
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './app/javascript')
    }
  }
})
