import { defineConfig, type Plugin } from 'vite'
import { svelte } from '@sveltejs/vite-plugin-svelte'
import tailwindcss from '@tailwindcss/vite'
import fs from 'node:fs'
import path from 'node:path'

function saveBacktestPlugin(): Plugin {
  return {
    name: 'save-backtest-plugin',
    configureServer(server) {
      server.middlewares.use('/api/save-backtest', (req, res) => {
        if (req.method !== 'POST') {
          res.statusCode = 405
          res.setHeader('Content-Type', 'application/json')
          res.end(JSON.stringify({ error: 'Method Not Allowed' }))
          return
        }

        let body = ''
        req.on('data', (chunk) => {
          body += chunk
        })
        req.on('end', () => {
          try {
            const { timeframe, rank, fileData } = JSON.parse(body)
            if (!timeframe || !rank || !fileData) {
              res.statusCode = 400
              res.setHeader('Content-Type', 'application/json')
              res.end(JSON.stringify({ error: 'Missing parameters (timeframe, rank, fileData)' }))
              return
            }

            const tf = String(timeframe).toLowerCase().trim()
            const rk = Number(rank)
            const targetDir = path.resolve(import.meta.dirname, 'src/data/backtests', tf)
            fs.mkdirSync(targetDir, { recursive: true })
            const targetFile = path.join(targetDir, `${rk}.json`)
            fs.writeFileSync(targetFile, JSON.stringify(fileData, null, 2), 'utf-8')

            res.statusCode = 200
            res.setHeader('Content-Type', 'application/json')
            res.end(JSON.stringify({ success: true, relativePath: `src/data/backtests/${tf}/${rk}.json` }))
          } catch (err: any) {
            res.statusCode = 500
            res.setHeader('Content-Type', 'application/json')
            res.end(JSON.stringify({ error: err?.message || 'Failed to write file' }))
          }
        })
      })
    }
  }
}

import { marketDataPlugin } from './src/server/marketApiPlugin.ts'

// https://vite.dev/config/
export default defineConfig({
  plugins: [
    tailwindcss(),
    svelte(),
    saveBacktestPlugin(),
    marketDataPlugin()
  ],
  resolve: {
    dedupe: ['svelte']
  }
})

