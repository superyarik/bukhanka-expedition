// The first lines of the page, put there by shader_list.cjs together with the list of the game's shaders.
//
// The engine builds a shader when something is drawn with it for the first time and waits for the answer: on a first
// visit seconds of a still picture, at the gas, the take-off and the first night. A browser builds many shaders at
// once if nobody asks after each of them. So a worker with a WebGL context of its own hands them all over while the
// game is loading, and the engine later gets them from the browser's cache.
//
// That helps only where the browser can be asked whether a shader is ready without waiting for it
// (KHR_parallel_shader_compile), keeps what it has built and gives it to another context. The last two are measured:
// here, in a second context, and in the context of the game itself (`helps`). Firefox lacks the first: there a worker
// that waits holds up the game as well, and the first visit took 37 s instead of 24. Where one of them fails, where
// there is no worker and after any error `helps` says no, the game draws nothing beforehand (web_shaders.gd) and loads
// as it would without this file. What was found out is kept for the next visit, until the next version of the game.
//
// Chrome on Android lacks the first too, and keeps nothing for the next visit. There the page itself hands all shaders
// over, in the context of the game, and asks for none: the browser builds them one by one beside the processor, which
// builds the world meanwhile. When the engine wants a program it gets the one that is there (`handOver`).
(() => {
    const tag = document.getElementById('shader-list');
    if (!tag) return;
    const list = tag.textContent;
    tag.remove();

    // The notes: {made, cold: ms for six new programs, helps, useless, done: {page: programs that the browser has}}.
    // Storage may be blocked, or hold anything.
    const NOTES = 'bukhanka-shaders', CHOICE = 'bukhanka-graphics';
    const made = list.slice(-12); // a gzip ends with its checksum: another version has another list
    const read = (key) => { try { return localStorage.getItem(key); } catch (error) { return null; } };
    const write = (key, text) => { try { localStorage.setItem(key, text); } catch (error) { /* for this visit only */ } };
    let notes = null;
    try { notes = JSON.parse(read(NOTES)); } catch (error) { /* not ours */ }
    if (!notes || notes.made !== made || typeof notes.done !== 'object' || !notes.done) notes = {made, done: {}};
    const keep = () => write(NOTES, JSON.stringify(notes));

    // Other graphics, other shaders: each has a page of the list. A touch screen gets the graphics of a phone, the same
    // question as MobileQuality.handheld() asks. Anything but a known choice is «Авто».
    const touch = 'ontouchstart' in window;
    const pageOf = (choice) => touch ? (/^(balanced|ultra)$/.test(choice) ? 'touch-balanced' : 'touch') : choice === 'mobile' ? 'desktop-mobile' : 'desktop';

    let page = pageOf(read(CHOICE)), worker = null;
    let all = null, handed = null; // for `hand`: the unpacked list, and what `handOver` gives back
    if (touch) unpack(list).then((unpacked) => { all = unpacked; }).catch(() => { /* an old browser, or a broken list */ });
    let now = {page, done: 0, under: 1, over: true}; // what the worker has told

    const had = () => Number(notes.done[page]) || 0;
    const start = () => {
        now = {page, done: 0, under: 1, over: true};
        if (notes.useless) return;
        try {
            const code = `const unpack = ${unpack};\nconst work = ${prime};\nconst job = {};\nlet tell;\nonmessage = ({data}) => { Object.assign(job, data); if (!tell) { tell = (words) => postMessage(words); work(job, tell).catch(() => {}).then(() => { tell({over: true}); close(); }); } };`;
            const ours = new Worker(URL.createObjectURL(new Blob([code], {type: 'text/javascript'})));
            ours.onmessage = ({data}) => {
                if (ours !== worker || !data || Array.isArray(data)) return;
                Object.assign(now, data);
                if (data.useless) notes.useless = true;
                if (data.cold) notes.cold = data.cold;
                if (data.lost) notes.done = {}; // the browser has thrown them away
                if (now.done > (notes.done[now.page] || 0)) notes.done[now.page] = now.done;
                if (data.cold || now.over) keep();
                if (now.over && now.page !== page) start(); // another choice came when it had just ended
            };
            ours.onerror = () => { if (ours === worker) now.over = true; };
            worker = ours;
            now.over = false;
            // A touch screen: two at once, an iPhone has not been measured (Chrome on Android builds nothing here). Elsewhere
            // the browser builds as many at once as there are cores: some stay free, or a shader that the game itself asks
            // for would wait behind all of these.
            const room = touch ? 2 : Math.max(2, Math.round((navigator.hardwareConcurrency || 4) * 2 / 3));
            // Without notes nobody knows which programs the browser has: then all or none.
            worker.postMessage({list, page, room, cold: Number(notes.cold), had: Object.keys(notes.done).length ? had() : undefined});
            notes.done[page] = had(); // a visit that ends early leaves a part, and the next one is to know that
            keep();
        } catch (error) { now.over = true; /* an old browser */ }
    };
    start();

    // For the game: web_shaders.gd. The answers: 1 yes, 0 no, -1 not known yet.
    window.shaderPrimer = {
        /** The graphics of the next start, which reads them above. What is for this run only is not told here. */
        remember: (choice) => write(CHOICE, choice),
        /** The graphics in force: at each start, and before each change of them in the game. It wins over what was read here. */
        choose(choice) {
            if (page === pageOf(choice)) return;
            page = pageOf(choice);
            if (now.over) start(); else worker.postMessage({page, had: had()});
        },
        /** Are the shaders of the graphics that were chosen last there, as far as they will be? */
        prepared: () => now.over ? 1 : -1,
        /** Before the game builds its world: from now on the page stands still, and the browser has nothing to do but this. */
        hand() {
            if (!all || handed || !/Chrome\//.test(navigator.userAgent)) return 0; // Firefox loads twice as long this way
            try {
                const gl = document.querySelector('canvas').getContext('webgl2');
                if (!notes.useless && gl.getExtension('KHR_parallel_shader_compile')) return 0; // the worker does it
                handed = handOver(gl, all.pages[page], (index) => all.textsOf(index, gl));
                return 1;
            } catch (error) { return 0; /* as without this file */ }
        },
        /** Once the start view is drawn: does the game itself get from the browser what the worker has built? */
        helps() {
            if (handed) return handed.finish(), 1;
            if (notes.useless) return 0;
            if (now.page !== page || now.done < now.under) return now.over ? 0 : -1;
            if (!notes.helps) {
                try { notes.helps = measure(now.sample); } catch (error) { return 0; }
                if (!notes.helps) { notes.useless = true; this.stop(); }
                keep();
            }
            return notes.helps ? 1 : 0;
        },
        /** The cover goes: from now on all cores are for the drive. */
        stop() {
            if (!now.over) worker.postMessage({stop: true});
            if (handed) handed.forget();
            all = null;
            keep();
        }
    };

    /** In the context of the game: a program that the worker has built, against nearly the same one that nobody knows. */
    function measure(sample) {
        const gl = document.querySelector('canvas').getContext('webgl2');
        const time = (texts) => {
            const from = performance.now(), program = gl.createProgram();
            const parts = texts.map((text, i) => {
                const shader = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
                gl.shaderSource(shader, text);
                gl.compileShader(shader);
                gl.attachShader(program, shader);
                return shader;
            });
            gl.linkProgram(program);
            const good = gl.getProgramParameter(program, gl.LINK_STATUS); // waits
            parts.forEach((part) => gl.deleteShader(part));
            gl.deleteProgram(program);
            if (!good) throw new Error('the browser refuses a shader of the list');
            return performance.now() - from;
        };
        return sample.some(([known, fresh]) => time(known) < time(fresh) / 2); // twice: the first may meet a busy moment
    }

    /**
     * Links the programs of `order` in the context of the game without asking for an answer. Then the engine gets them: it
     * makes a program of its own as always, and when it links one with the texts of a program that is there, every call
     * for its own goes to that one. What is not in the list it builds itself. `finish` hands over all that is left, `forget` lets go of the texts (30 MB)
     * that are not needed any more.
     */
    function handOver(gl, order, textsOf) {
        const OF_A_PROGRAM = ['useProgram', 'getProgramParameter', 'getProgramInfoLog', 'getUniformLocation', 'getActiveUniform', 'getActiveUniforms',
            'getActiveAttrib', 'getAttribLocation', 'getUniformBlockIndex', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'uniformBlockBinding'];
        const plain = {};
        for (const name of ['bufferData', 'shaderSource', 'compileShader', 'getShaderParameter', 'deleteShader', 'attachShader', 'linkProgram', 'deleteProgram', ...OF_A_PROGRAM])
            plain[name] = gl[name].bind(gl);
        const there = new Map(), known = new Set(), keyOf = (texts) => texts.join('\0');
        const link = (texts) => {
            const program = gl.createProgram();
            texts.forEach((text, i) => {
                const shader = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
                plain.shaderSource(shader, text);
                plain.compileShader(shader);
                plain.attachShader(program, shader);
                plain.deleteShader(shader); // it stays as long as its program
                known.add(text);
            });
            plain.linkProgram(program);
            there.set(keyOf(texts), [program, texts]);
            return program;
        };
        // The browser takes some 16 MB of texts, a good hundred programs; who gives it more waits until it has built them
        // all. So fifty go at once, and the others one by one, a little faster than it builds them: with the meshes of the
        // world, which the engine hands over all the time while it builds that. How fast is that? Five of them tell.
        const AT_ONCE = 50, SOME = 5, rest = order.slice();
        gl.finish(); // what the game has asked for up to now
        let start = performance.now();
        for (let i = 0; i < SOME; i++) {
            const [one] = rest.splice(Math.floor(rest.length * (i + 0.5) / SOME), 1);
            if (!plain.getProgramParameter(link(textsOf(one)), gl.LINK_STATUS)) throw new Error('the browser refuses a shader of the list');
        }
        const each = (performance.now() - start) / SOME * 0.9;
        start = performance.now();
        const handOut = (many) => {
            rest.splice(0, many).forEach((index) => link(textsOf(index)));
            gl.flush();
            if (!rest.length) delete gl.bufferData;
        };
        let given = 0;
        gl.bufferData = (...data) => {
            plain.bufferData(...data);
            const due = Math.floor((performance.now() - start) / each) - given;
            if (due > 0) handOut(due);
            given += due;
        };
        handOut(AT_ONCE);

        const text = new Map(), parts = new Map(), waiting = new Set(); // shaders of the engine that are not compiled yet
        const instead = new Map(); // the program of the engine -> the one that was there
        const compile = (shader) => {
            if (!waiting.delete(shader)) return;
            plain.shaderSource(shader, text.get(shader));
            plain.compileShader(shader);
        };
        Object.assign(gl, {
            shaderSource: (shader, source) => { text.set(shader, source); },
            compileShader(shader) {
                waiting.add(shader);
                if (!known.has(text.get(shader))) compile(shader);
            },
            getShaderParameter: (shader, name) => name === gl.COMPILE_STATUS && waiting.has(shader) || plain.getShaderParameter(shader, name),
            deleteShader(shader) {
                text.delete(shader);
                waiting.delete(shader);
                plain.deleteShader(shader);
            },
            attachShader(program, shader) {
                parts.set(program, [...parts.get(program) || [], shader]);
                plain.attachShader(program, shader);
            },
            linkProgram(program) {
                const own = parts.get(program), isVertex = (shader) => plain.getShaderParameter(shader, gl.SHADER_TYPE) === gl.VERTEX_SHADER;
                const key = keyOf([own.find(isVertex), own.find((shader) => !isVertex(shader))].map((shader) => text.get(shader)));
                const [ready] = there.get(key) || [];
                there.delete(key); // for one program only: each has its own numbers
                if (ready && plain.getProgramParameter(ready, gl.LINK_STATUS)) instead.set(program, ready);
                else {
                    own.forEach(compile);
                    plain.linkProgram(program);
                }
                own.forEach((shader) => text.delete(shader));
                parts.delete(program);
            },
            deleteProgram(program) {
                if (instead.has(program)) plain.deleteProgram(instead.get(program));
                instead.delete(program);
                plain.deleteProgram(program);
            },
            ...Object.fromEntries(OF_A_PROGRAM.map((name) => [name, (program, ...more) => plain[name](instead.get(program) || program, ...more)]))
        });
        return {
            finish: () => handOut(rest.length),
            forget() {
                known.clear();
                for (const [, texts] of there.values()) texts.forEach((one) => known.add(one));
            }
        };
    }

    // Runs in the page and in the worker.
    async function unpack(list) {
        const packed = Uint8Array.from(atob(list), (letter) => letter.charCodeAt(0));
        // Not by way of a Blob: in a page from the disk WebKit does not let a worker read one.
        const gzip = new DecompressionStream('gzip'), into = gzip.writable.getWriter();
        for (const step of [into.write(packed), into.close()]) step.catch(() => {}); // a broken list: the next line says so
        const {lines, texts, programs, pages, under} = await new Response(gzip.readable).json();
        let words = null;
        const textsOf = (index, gl) => {
            if (!words) { // the one line that the engine writes by the limits of the graphics card
                const lights = gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE) < 65536 ? 64 : 256;
                words = lines.map((line) => line.replace(/^#define MAX_LIGHTS \d+$/, `#define MAX_LIGHTS ${lights}`));
            }
            return programs[index].map((text) => texts[text].map((line) => words[line]).join('\n'));
        };
        return {pages, under, textsOf};
    }

    // Runs in the worker, so it can use nothing from above but `unpack`. `job` may change meanwhile: another page, or stop.
    async function prime(job, tell) {
        const LIMIT = 60000; // ms. On slow cores all of it took 42 s, and the first picture of the game 89
        const from = performance.now(), contexts = [];
        const open = () => {
            const gl = new OffscreenCanvas(1, 1).getContext('webgl2');
            contexts.push(gl);
            // As the engine does: what is switched on is a part of the key in the cache.
            for (const name of gl.getSupportedExtensions())
                if (!/lose_context|debug/.test(name)) gl.getExtension(name);
            return {gl, parallel: gl.getExtension('KHR_parallel_shader_compile'), waiting: []};
        };
        try {
            // All of them now: a worker gets a context only with the help of the page, which will soon stand still for the engine.
            const first = open();
            if (!first.parallel) return;
            const second = open(), third = open(), {gl} = first;
            const {pages, under, textsOf: both} = await unpack(job.list), textsOf = (index) => both(index, gl);
            // The same program for the eye, a new one for every cache. Live code that never does anything: a comment is not enough.
            const fresh = ([vertex, fragment]) => {
                const at = fragment.indexOf('{', fragment.lastIndexOf('void main()')) + 1;
                return [vertex, `${fragment.slice(0, at)}\n/* shader_primer */ if (gl_FragCoord.x * ${(1 + Math.random()).toFixed(9)} < -1e9) discard;${fragment.slice(at)}`];
            };

            const built = new Set(), handed = new Set();
            const hand = ({gl, waiting}, index, texts = textsOf(index)) => {
                const program = gl.createProgram();
                const parts = texts.map((text, i) => {
                    const shader = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
                    gl.shaderSource(shader, text);
                    gl.compileShader(shader);
                    gl.attachShader(program, shader);
                    return shader;
                });
                gl.linkProgram(program);
                gl.flush();
                waiting.push({index, program, parts});
            };
            const settle = async (context, most) => {
                const {gl, parallel} = context;
                while (context.waiting.length > most) {
                    await new Promise((next) => setTimeout(next, 4));
                    if (job.stop) throw new Error('enough');
                    if (gl.isContextLost()) throw new Error('the browser has taken the context away');
                    context.waiting = context.waiting.filter(({index, program, parts}) => {
                        // The only question that never waits for the answer.
                        if (!gl.getProgramParameter(program, parallel.COMPLETION_STATUS_KHR)) return true;
                        gl.getProgramParameter(program, gl.LINK_STATUS); // it is ready: now the browser may keep it
                        parts.forEach((part) => gl.deleteShader(part));
                        gl.deleteProgram(program);
                        if (context === first) built.add(index);
                        return false;
                    });
                }
            };
            const order = () => pages[job.page];
            let sample = null;
            const say = () => {
                const missing = order().findIndex((index) => !built.has(index)), done = missing < 0 ? order().length : missing;
                const news = {page: job.page, done, under: under[job.page]};
                // The last ones that the game draws under its cover: it has not built them itself for its first picture.
                if (!sample && done >= news.under) news.sample = sample = order().slice(0, done).slice(news.under - 2, news.under).map(textsOf).map((texts) => [texts, fresh(texts)]);
                tell(news);
            };
            const time = async (context, some, change = (texts) => texts) => {
                const start = performance.now();
                some.forEach((index) => hand(context, index, change(textsOf(index))));
                await settle(context, 0);
                return performance.now() - start;
            };

            // Six from all over the list. Much faster than new ones: the browser still has them from a former visit, and what
            // that visit has built would only take time from the game. Otherwise they are built again in a second context: a
            // browser that is not faster then keeps nothing that the game could use. Twice, for it may be a busy moment.
            const known = job.had || order().length;
            const some = [1, 2, 3, 4, 5, 6].map((sixth) => order()[Math.ceil(known * sixth / 6) - 1]);
            const cold = job.cold || await time(first, some, fresh);
            const kept = await time(first, some) < cold / 2;
            if (!kept && await time(second, some) > cold / 2 && await time(third, some) > cold / 2) return tell({useless: true});
            tell({cold, lost: !kept && job.had > 0});
            const seen = new Set();
            const look = () => { // what of a page is there already
                if (!seen.has(job.page) && kept) order().slice(0, job.had ?? order().length).forEach((index) => built.add(index));
                seen.add(job.page);
            };
            // In the order of need.
            for (;;) {
                look();
                say();
                const next = performance.now() - from > LIMIT ? undefined : order().find((index) => !handed.has(index) && !built.has(index));
                if (next === undefined && !first.waiting.length) break;
                if (next !== undefined) { handed.add(next); hand(first, next); }
                await settle(first, next === undefined ? 0 : job.room - 1);
            }
            say();
        } finally {
            contexts.forEach((gl) => gl?.getExtension('WEBGL_lose_context')?.loseContext()); // their memory is free at once
        }
    }
})();
