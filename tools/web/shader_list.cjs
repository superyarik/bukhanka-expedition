#!/usr/bin/env node
// node shader_list.cjs <web folder>: puts the list of the game's shaders and shader_primer.js into its index.html.
//
// The folder is an export of the preset Web or Web Offline. Chromium plays shader_tour.gd in it once for each of PAGES,
// and every program that the engine links is written down. The game runs by a fixed step and a clock of frames, so the
// same export gives the same list, byte for byte. Start it after every export and before tools/desktop/offline.py: the
// list names the index.pck and index.wasm it was made from, and offline.py and tests/web_shaders.gd refuse others.
// It takes about five minutes.
// Needs Playwright (NODE_PATH) and its Chromium (CHROMIUM_EXE, if it is not the one of this Playwright).
const crypto = require('node:crypto'), fs = require('node:fs'), http = require('node:http'), path = require('node:path'), zlib = require('node:zlib');
const ENGINE = '<script src="index.js"></script>'; // the line of the template before which the primer goes
// What has shaders of its own: the device and the player's choice of the graphics. «Высокий» has those of «Сбалансированный»
// in a browser, and «Авто» is «Сбалансированный» with a mouse and «Экономный» on a touch screen: graphics_profile.gd.
const PAGES = {'desktop': [false, 'balanced'], 'desktop-mobile': [false, 'mobile'], 'touch': [true, 'mobile'], 'touch-balanced': [true, 'balanced']};
const TYPES = {'.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.png': 'image/png', '.webp': 'image/webp', '.wasm': 'application/wasm'};

/** A server for one folder on a port of its own; `change` may rewrite the page. */
async function serve(folder, change = (page) => page) {
    const server = http.createServer((request, response) => {
        const name = decodeURIComponent(new URL(request.url, 'http://x').pathname).slice(1) || 'index.html';
        const file = path.join(folder, path.basename(name));
        if (!fs.existsSync(file)) return response.writeHead(404).end();
        const body = fs.readFileSync(file);
        response.writeHead(200, {'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-cache'});
        response.end(name === 'index.html' ? change(body.toString()) : body);
    });
    await new Promise((ready) => server.listen(0, '127.0.0.1', ready));
    return {url: `http://127.0.0.1:${server.address().port}/index.html`, close: () => server.close()};
}

/** Options of a browser and of a page in it. */
const launch = (name) => name !== 'chromium' ? {} : {executablePath: process.env.CHROMIUM_EXE,
    args: [process.platform === 'darwin' ? '--use-angle=metal' : '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required']};
const screen = (touch) => touch ? {viewport: {width: 844, height: 390}, hasTouch: true, isMobile: true} : {viewport: {width: 1280, height: 720}};

/** In the page: remembers the two texts of every program. */
function watch() {
    window.shaderPrimer = {choose() {}, remember() {}, hand() {}, prepared: () => 1, helps: () => 1, stop() { window.under ??= window.linked.length; }}; // as with a list
    // The engine seeds its random numbers by the clock: a clock of frames, and every drive is the same.
    const frame = requestAnimationFrame.bind(window);
    let clock = 0;
    performance.now = () => clock;
    Date.now = () => 1.8e12 + clock;
    window.requestAnimationFrame = (draw) => frame(() => {
        if (window.linked.length) clock += 1000 / 30; // not while the files are loaded
        draw(clock);
    });
    const gl = WebGL2RenderingContext.prototype, text = new WeakMap(), parts = new WeakMap();
    const {shaderSource, attachShader, linkProgram} = gl;
    window.linked = [];
    window.odd = [];
    gl.shaderSource = function (shader, source) { text.set(shader, source); return shaderSource.call(this, shader, source); };
    gl.attachShader = function (program, shader) {
        parts.set(program, [...(parts.get(program) || []), shader]);
        return attachShader.call(this, program, shader);
    };
    gl.linkProgram = function (program) {
        // vertex before fragment, whatever the order in which they were attached
        const both = parts.get(program).sort((a) => this.getShaderParameter(a, this.SHADER_TYPE) === this.VERTEX_SHADER ? -1 : 1);
        window.linked.push(both.map((shader) => text.get(shader)));
        return linkProgram.call(this, program);
    };
    // Both change what is linked. This engine uses neither; the primer would have to repeat them.
    for (const name of ['bindAttribLocation', 'transformFeedbackVaryings'])
        gl[name] = () => window.odd.push(name);
}

/** The programs of one drive, in the order of need: [[vertex text, fragment text], ...], and how many of them are drawn under the cover. */
async function record(folder, [touch, choice]) {
    const tour = fs.readFileSync(path.join(__dirname, 'shader_tour.gd'), 'utf8');
    const files = {'/override.cfg': '[autoload]\n\nTour="*res://shader_tour.gd"\n', '/shader_tour.gd': tour};
    const server = await serve(folder, (page) => once(once(clean(page), '"args":[]', `"args":["--fixed-fps","30","--","--gfx-profile=${choice}"]`), 'engine.startGame({',
        `engine.init('index').then(() => { for (const [name, text] of Object.entries(${JSON.stringify(files)})) engine.copyToFS(name, new TextEncoder().encode(text).buffer); });\nengine.startGame({`));
    const browser = await require('playwright').chromium.launch(launch('chromium'));
    let late;
    try {
        const page = await (await browser.newContext(screen(touch))).newPage();
        await page.addInitScript(watch);
        await new Promise((done, fail) => {
            late = setTimeout(() => fail(new Error('the tour has not ended in 5 minutes')), 300000);
            page.on('pageerror', fail);
            page.on('console', (message) => {
                if (message.text().startsWith('TOUR done')) done();
                else if (message.type() === 'error' || /SCRIPT ERROR|SHADER ERROR/.test(message.text())) fail(new Error(message.text()));
            });
            page.goto(server.url).catch(fail);
        });
        const odd = await page.evaluate(() => window.odd);
        if (odd.length) throw new Error('the primer does not know how to repeat ' + odd[0]);
        return await page.evaluate(() => ({linked: window.linked, under: window.under}));
    } finally {
        clearTimeout(late);
        await browser.close();
        server.close();
    }
}

/** The texts share nearly all their lines: a dictionary of lines, and each text as their numbers. */
function pack(pages, made) {
    const number = (map, key) => map.get(key) ?? map.set(key, map.size).get(key);
    const lines = new Map(), texts = new Map(), programs = new Map();
    const list = {made, pages: {}, under: {}};
    for (const [page, {linked, under}] of Object.entries(pages)) {
        const order = linked.map((pair) => number(programs, pair.map((text) => number(texts, text)).join()));
        list.pages[page] = [...new Set(order)];
        list.under[page] = new Set(order.slice(0, under)).size;
        if (!(list.under[page] > 1)) throw new Error('the game has not told when its cover was gone, see web_shaders.gd');
    }
    list.programs = [...programs.keys()].map((pair) => pair.split(',').map(Number));
    list.texts = [...texts.keys()].map((text) => text.split('\n').map((line) => number(lines, line)));
    list.lines = [...lines.keys()];
    if (!/^(64|256)$/.test(list.lines.filter((line) => line.startsWith('#define MAX_LIGHTS ')).map((line) => line.slice(19)).join()))
        throw new Error('the engine has changed its line MAX_LIGHTS, see shader_primer.js');
    return zlib.gzipSync(JSON.stringify(list), {level: 9}).toString('base64');
}

/** The list of a page, or null. */
function unpack(page) {
    const found = /<script type="application\/octet-stream" id="shader-list">([^<]*)<\/script>/.exec(page);
    return found && JSON.parse(zlib.gunzipSync(Buffer.from(found[1], 'base64')));
}

function once(text, old, fresh) {
    if (text.split(old).length !== 2) throw new Error(`Unexpected Godot web template, expected one ${old}`);
    return text.replace(old, () => fresh);
}

/** The page without a former list and primer. */
const clean = (page) => page.replace(/<!-- shaders -->[^]*<!-- \/shaders -->\n/, '');

const sum = (file) => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');

async function main([folder]) {
    if (!folder) throw new Error('node shader_list.cjs <web folder>');
    const file = path.join(folder, 'index.html');
    const drives = {};
    for (const [page, what] of Object.entries(PAGES)) drives[page] = await record(folder, what); // not together: two games are a load
    const list = pack(drives, {pck: sum(path.join(folder, 'index.pck')), wasm: sum(path.join(folder, 'index.wasm'))});
    const primer = fs.readFileSync(path.join(__dirname, 'shader_primer.js'), 'utf8').trimEnd();
    fs.writeFileSync(file, once(clean(fs.readFileSync(file, 'utf8')), ENGINE,
        `<!-- shaders -->\n<script type="application/octet-stream" id="shader-list">${list}</script>\n<script>\n${primer}\n</script>\n<!-- /shaders -->\n${ENGINE}`));
    const {pages, under, texts} = unpack(fs.readFileSync(file, 'utf8'));
    console.log(`${file}: programs ${Object.keys(pages).map((page) => `${page} ${pages[page].length} (${under[page]} under the cover)`).join(', ')}, texts ${texts.length}, list ${Math.round(list.length / 1024)} KB`);
}

module.exports = {serve, launch, screen, unpack, clean, once, PAGES};
if (require.main === module) main(process.argv.slice(2)).catch((error) => { console.error(error); process.exitCode = 1; });
