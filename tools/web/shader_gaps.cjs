#!/usr/bin/env node
// node shader_gaps.cjs <web folder | Bukhanka-Expedition.html> [page] [chromium|webkit|firefox] [mode] [out]
//
// Where the game stops in a browser and on what. A drive of a minute with real keys: gas, turn, map, cameras, take-off,
// landing, night, winter. Every frame longer than 150 ms is printed with the time that the page spent in shader calls in it.
// page: desktop, desktop-mobile (a mouse, and «Экономный» chosen before), touch, touch-balanced.
// mode: cold, every shader gets a text that no cache has seen, as on the first visit of a player. kept, one browser with a
// folder of its own plays twice. switch, as cold, and then the other graphics are chosen in the menu. Two browsers that the
// list does not fit, each with two first visits: foreign, the primer builds other texts than the game asks for, so its
// work is of no use; single, there is no KHR_parallel_shader_compile.
// With [out] the frames go to out.json, pictures to out-*.png.
// Measures time: start it alone on the computer. Playwright as in shader_list.cjs; the other browsers need
// PLAYWRIGHT_BROWSERS_PATH if they lie elsewhere.
const fs = require('node:fs'), os = require('node:os'), path = require('node:path'), {pathToFileURL} = require('node:url');
const {serve, launch, screen, unpack, once, PAGES} = require('./shader_list.cjs');
const LONG = 150; // ms
// The keys in the menu «Графика», from the choice of each page to one with other shaders.
const SWITCH = {'desktop': ['s', 'Enter'], 'desktop-mobile': ['s', 'Enter'], 'touch': ['s', 's', 'Enter'], 'touch-balanced': ['w', 'Enter']};

/** In the page and, for the primer, in its worker. */
function hook(seed, single) {
    if (single) {
        const all = WebGL2RenderingContext.prototype, {getExtension} = all;
        all.getExtension = function (name) { return /parallel_shader/.test(name) ? null : getExtension.call(this, name); };
    }
    const gl = WebGL2RenderingContext.prototype, type = new WeakMap(), text = new WeakMap(), parts = new WeakMap();
    const {createShader, shaderSource, attachShader, linkProgram} = gl;
    const spent = self.__spent = {ms: 0, links: 0};
    self.__linked = []; // when, and a number for the two texts as the game wrote them
    self.__sum = (words) => { let h = 5381; for (const word of words) for (let i = 0; i < word.length; i++) h = (h * 33 ^ word.charCodeAt(i)) >>> 0; return h; };
    gl.createShader = function (kind) { const made = createShader.call(this, kind); type.set(made, kind); return made; };
    gl.shaderSource = function (shader, source) {
        text.set(shader, source);
        if (seed && source.startsWith('#version 300 es')) {
            // Live code that never does anything; the type is known without asking the browser, which would wait.
            const vertex = type.get(shader) === this.VERTEX_SHADER, at = source.indexOf('{', source.lastIndexOf('void main()')) + 1;
            source = vertex ? source.replace(/}\s*$/, `if(float(gl_VertexID)*${seed}<-1e9)gl_Position.x+=1.0;}\n`)
                : source.slice(0, at) + `\nif(gl_FragCoord.x*${seed}<-1e9)discard;` + source.slice(at);
        }
        return shaderSource.call(this, shader, source);
    };
    gl.attachShader = function (program, shader) { parts.set(program, [...(parts.get(program) || []), shader]); return attachShader.call(this, program, shader); };
    gl.linkProgram = function (program) {
        if (parts.get(program).some((shader) => text.get(shader).includes('/* shader_primer */'))) return linkProgram.call(this, program); // it measures
        spent.links++;
        self.__linked.push([performance.now(), self.__sum(parts.get(program).sort((a) => type.get(a) === this.VERTEX_SHADER ? -1 : 1).map((shader) => text.get(shader)))]);
        return linkProgram.call(this, program);
    };
    for (const name of ['shaderSource', 'compileShader', 'linkProgram', 'getShaderParameter', 'getProgramParameter', 'getShaderInfoLog', 'getProgramInfoLog', 'getUniformLocation', 'getUniformBlockIndex']) {
        const old = gl[name];
        gl[name] = function (...args) { const from = performance.now(); try { return old.apply(this, args); } finally { spent.ms += performance.now() - from; } };
    }
}

function watch({hookText, seed, foreign, single, choice}) {
    if (choice) localStorage.setItem('bukhanka-graphics', choice);
    const run = `(${hookText})(${JSON.stringify(seed)}, ${single});`;
    (0, eval)(run);
    const inWorker = foreign ? run.replace(JSON.stringify(seed), '"1.987654321"') : run;
    const Plain = Worker, address = URL.createObjectURL.bind(URL);
    const blobs = {}; // by address: in a page from the disk a worker cannot load a second one
    URL.createObjectURL = (blob) => { const url = address(blob); blobs[url] = blob; return url; };
    self.__primer = {from: 0, to: 0};
    self.Worker = function (url) { // the primer: same seed, and the time of its work
        self.__primer.from = performance.now();
        const worker = new Plain(address(new Blob([inWorker, '{ const end = close; close = () => { postMessage([self.__linked.length, performance.timeOrigin + performance.now()]); end(); }; }\n', blobs[url]])));
        worker.addEventListener('message', ({data}) => Array.isArray(data) && Object.assign(self.__primer, {programs: data[0], to: data[1] - performance.timeOrigin}));
        return worker;
    };
    self.__frames = [];
    let last = 0;
    const tick = () => {
        const now = performance.now();
        if (last) self.__frames.push([last, now - last, self.__spent.ms, self.__spent.links]);
        self.__spent.ms = self.__spent.links = 0;
        last = now;
        requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
}

async function visit(context, url, out, seed, {choice, foreign, single, change}) {
    const page = await context.newPage(), errors = [], marks = [];
    page.on('pageerror', (error) => errors.push(String(error)));
    page.on('console', (message) => { if (message.type() === 'error' || /SCRIPT ERROR|SHADER ERROR/.test(message.text())) errors.push(message.text()); });
    await page.addInitScript(watch, {hookText: hook.toString(), seed, foreign, single, choice});
    await page.goto(url, {timeout: 120000});
    await page.waitForSelector('#status', {state: 'detached', timeout: 120000});
    const started = await page.evaluate(() => performance.now());
    // The game may still stand behind a splash of its own, its warm-up of the shaders: three seconds without a long frame
    // and without a new shader are the start of the drive.
    await page.waitForFunction(() => { const now = performance.now(); return now - self.__frames[0][0] > 3000 && self.__frames.every(([at, ms, , links]) => at + ms < now - 3000 || ms < 100 && !links); }, null, {timeout: 120000, polling: 100});
    const loaded = await page.evaluate(() => performance.now()) - 3000;
    const mark = async (name) => marks.push([await page.evaluate(() => performance.now()), name]);
    const shot = async (name) => { if (out) { await mark('picture'); await page.screenshot({path: `${out}-${name}.png`}); } };
    const hold = async (name, keys, ms) => {
        await mark(name);
        for (const key of keys) await page.keyboard.down(key);
        await page.waitForTimeout(ms);
        for (const key of keys) await page.keyboard.up(key);
    };
    const press = async (name, key, ms) => { await mark(name); await page.keyboard.press(key, {delay: 80}); await page.waitForTimeout(ms); };
    await mark('wait');
    await page.mouse.click(400, 200);
    await page.waitForTimeout(1000);
    await hold('gas', ['w'], 4000);
    await hold('turn', ['w', 'a'], 2000);
    await hold('brake', ['s'], 1500);
    await shot('drive');
    await press('map', 'k', 1000); // the map, the logbook, the bus routes, closed
    for (let i = 0; i < 3; i++) await press('map', 'k', 300);
    for (let i = 0; i < 5; i++) await press('camera', 'c', 700);
    await press('take-off', 'h', 3500);
    await hold('fly', ['w'], 2000);
    await shot('fly');
    await press('landing', 'h', 4500);
    await press('night', 'l', 3500);
    await hold('night gas', ['w'], 2000);
    await shot('night');
    await press('winter', 'j', 3500);
    await hold('winter gas', ['w'], 2000);
    await shot('winter');
    if (change) {
        await press('menu', ',', 1000);
        for (const key of change) await page.keyboard.press(key, {delay: 80});
        await mark('switch');
        await page.waitForTimeout(20000);
        await hold('then gas', ['w'], 3000);
        await press('then day', 'l', 3500);
        await press('then summer', 'j', 3500);
        await shot('switch');
    }
    const result = await page.evaluate(() => ({frames: self.__frames, linked: self.__linked, primer: self.__primer}));
    await page.close();
    return {started, loaded, marks, errors, ...result};
}

function report(title, {started, loaded, marks, errors, frames, linked, primer}, known) {
    const during = (moment) => marks.findLast(([from]) => from < moment)?.[1] || 'loading';
    const strange = known ? linked.filter(([, sum]) => !known.has(sum)).map(([at]) => during(at)) : [];
    console.log(`${title}: first picture of the engine ${(started / 1000).toFixed(1)} s, drives ${(loaded / 1000).toFixed(1)} s, programs ${linked.length}` +
        (known ? `, not in the list ${strange.length}${strange.length ? ` (${[...new Set(strange)].join(', ')})` : ''}` : ', no list') +
        (primer.to ? `, primer ${primer.programs} programs from ${(primer.from / 1000).toFixed(1)} to ${(primer.to / 1000).toFixed(1)} s` : primer.from ? ', primer not finished' : ''));
    if (errors.length) console.log('  ERRORS', errors);
    const steps = new Map();
    for (const [at, ms, shaders, links] of frames) {
        const name = during(at + ms);
        const step = steps.get(name) || steps.set(name, {frames: 0, sum: 0, worst: 0, links: 0, long: []}).get(name);
        step.frames++; step.sum += ms; step.links += links; step.worst = Math.max(step.worst, ms);
        if (ms > LONG) step.long.push(`${ms.toFixed(0)} (shaders ${shaders.toFixed(0)})`);
    }
    for (const [name, step] of steps)
        console.log(`  ${name.padEnd(10)} frames ${String(step.frames).padStart(4)}  mean ${(step.sum / step.frames).toFixed(1).padStart(6)}  worst ${step.worst.toFixed(0).padStart(5)}  programs ${String(step.links).padStart(3)}  ${step.long.slice(0, 8).join(', ')}`);
}

async function main([what, device = 'desktop', name = 'chromium', mode = 'cold', out = '']) {
    if (!what || !(device in PAGES) || !['cold', 'kept', 'switch', 'foreign', 'single'].includes(mode)) throw new Error('node shader_gaps.cjs <web folder | file.html> [page] [browser] [cold|kept|switch|foreign|single] [out]');
    const file = what.endsWith('.html'), [touch, choice] = PAGES[device], own = device.includes('-');
    if (file && own) throw new Error('a page from the disk starts with «Авто»: desktop or touch');
    const server = file ? null : await serve(what, (page) => own ? once(page, '"args":[]', `"args":["--","--gfx-profile=${choice}"]`) : page);
    const url = file ? pathToFileURL(path.resolve(what)).href : server.url;
    const list = unpack(fs.readFileSync(file ? what : path.join(what, 'index.html'), 'utf8'));
    let known = null;
    if (list) {
        const scope = {}; // the same sum as in the page
        new Function('self', 'WebGL2RenderingContext', `(${hook})('')`)(scope, class {});
        const text = list.texts.map((lines) => lines.map((line) => list.lines[line]).join('\n'));
        const pages = mode === 'switch' ? Object.keys(PAGES).filter((page) => page.split('-')[0] === device.split('-')[0]) : [device];
        known = new Set(pages.flatMap((page) => list.pages[page] || []).map((index) => scope.__sum(list.programs[index].map((i) => text[i]))));
    }
    const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'shader-gaps-'));
    const context = await require('playwright')[name].launchPersistentContext(profile, {headless: true, ...launch(name), ...screen(touch)});
    try {
        const title = `${path.basename(what)} ${device} ${name} ${mode}`;
        const twice = ['kept', 'foreign', 'single'].includes(mode);
        for (let lap = twice ? 1 : 2; lap <= 2; lap++) {
            const result = await visit(context, url, lap === 2 ? out : '', mode === 'kept' ? '' : (1 + Math.random()).toFixed(9),
                {choice: own ? choice : '', foreign: mode === 'foreign', single: mode === 'single', change: mode === 'switch' && SWITCH[device]});
            report(twice ? `${title}, visit ${lap}` : title, result, known);
            if (out && lap === 2) fs.writeFileSync(out + '.json', JSON.stringify(result));
            if (result.errors.length) process.exitCode = 1;
        }
    } finally {
        await context.close();
        server?.close();
        fs.rmSync(profile, {recursive: true, force: true});
    }
}

main(process.argv.slice(2)).catch((error) => { console.error(error); process.exitCode = 1; });
