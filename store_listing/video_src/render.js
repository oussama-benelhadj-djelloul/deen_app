// Renders reel.html frame by frame and pipes PNG frames to ffmpeg.
// Usage: node render.js out.mp4 [duration]   |   node render.js shot 0,3.5,7
const { chromium } = require('/Users/laidlakhal/.npm/_npx/e41f203b7505f1fb/node_modules/playwright');
const { spawn } = require('child_process');
const FPS = 60;
(async () => {
  const [out, arg2] = process.argv.slice(2);
  const b = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    args: ['--allow-file-access-from-files', '--force-color-profile=srgb', '--hide-scrollbars'] });
  const pg = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  await pg.goto('file://' + __dirname + '/reel.html');
  await pg.evaluate(() => document.fonts.ready.then(() => Promise.all([...document.images].map(i => i.decode()))));
  if (out === 'shot') {
    for (const t of arg2.split(',')) { await pg.evaluate(`seek(${t})`); await pg.screenshot({ path: `shot_${t}.png` }); }
  } else {
    const dur = parseFloat(arg2 || '25');
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '12', '-profile:v', 'high', '-pix_fmt', 'yuv420p',
      '-vf', 'scale=out_color_matrix=bt709:out_range=tv',
      '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', out],
      { stdio: ['pipe', 'inherit', 'inherit'] });
    const n = Math.round(dur * FPS);
    for (let i = 0; i < n; i++) {
      await pg.evaluate(`seek(${i / FPS})`);
      const buf = await pg.screenshot({ type: 'png' });
      if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
      if (i % 150 === 0) console.log(i, '/', n);
    }
    ff.stdin.end(); await new Promise(r => ff.on('close', r));
  }
  await b.close();
})();
