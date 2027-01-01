// The first lines of the page, put there by shader_list.cjs together with the list of the game's shaders.
//
// The engine builds a shader when something is drawn with it for the first time and waits for the answer: on a first
// visit seconds of a still picture, at the gas, the take-off and the first night. A browser builds many shaders at
// once if nobody asks after each of them. So a worker with a WebGL context of its own hands them all over while the
// game is loading, and the engine later gets them from the browser's cache. The worker touches nothing of the game:
// without a worker, KHR_parallel_shader_compile or a fitting list, and after any error, the game runs as without it.
(() => {
    const tag = document.getElementById('shader-list');
    if (!tag) return;
    const list = tag.textContent;
    tag.remove();
    try {
        const code = `const work = ${prime};\nonmessage = ({data}) => work(data).catch(() => {}).then(close);`;
        const worker = new Worker(URL.createObjectURL(new Blob([code], {type: 'text/javascript'})));
        // the same question as MobileQuality.handheld() asks: a touch screen gets the graphics of a phone
        worker.postMessage({list, page: 'ontouchstart' in window ? 'touch' : 'desktop'});
    } catch (error) { /* an old browser */ }

    // Runs in the worker, so it can use nothing from above.
    async function prime({list, page}) {
        const gl = new OffscreenCanvas(1, 1).getContext('webgl2');
        const parallel = gl.getExtension('KHR_parallel_shader_compile');
        if (!parallel) return;
        // As the engine does: what is switched on is a part of the key in the cache.
        for (const name of gl.getSupportedExtensions())
            if (!/lose_context|debug/.test(name)) gl.getExtension(name);

        const packed = Uint8Array.from(atob(list), (letter) => letter.charCodeAt(0));
        // Not by way of a Blob: in a page from the disk WebKit does not let a worker read one.
        const gzip = new DecompressionStream('gzip'), into = gzip.writable.getWriter();
        for (const step of [into.write(packed), into.close()]) step.catch(() => {}); // a broken list: the next line says so
        const {lines, texts, programs, pages} = await new Response(gzip.readable).json();
        // The one line that the engine writes by the limits of the graphics card.
        const lights = gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE) < 65536 ? 64 : 256;
        const words = lines.map((line) => line.replace(/^#define MAX_LIGHTS \d+$/, `#define MAX_LIGHTS ${lights}`));

        let waiting = [];
        const hand = (index) => {
            const program = gl.createProgram();
            const parts = programs[index].map((text, i) => {
                const shader = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
                gl.shaderSource(shader, texts[text].map((line) => words[line]).join('\n'));
                gl.compileShader(shader);
                gl.attachShader(program, shader);
                return shader;
            });
            gl.linkProgram(program);
            gl.flush();
            waiting.push({program, parts});
        };
        const settle = async (most) => {
            while (waiting.length > most) {
                await new Promise((next) => setTimeout(next, 4));
                if (gl.isContextLost()) throw new Error('the browser has taken the context away');
                waiting = waiting.filter(({program, parts}) => {
                    // The only question that never waits for the answer.
                    if (!gl.getProgramParameter(program, parallel.COMPLETION_STATUS_KHR)) return true;
                    gl.getProgramParameter(program, gl.LINK_STATUS); // it is ready: now the browser may keep it
                    parts.forEach((part) => gl.deleteShader(part));
                    gl.deleteProgram(program);
                    return false;
                });
            }
        };

        // Six from all over the list go first. Ready at once: the browser still has them from a former visit, and all
        // the others would only take time from the game.
        const order = pages[page], from = performance.now();
        const first = [1, 2, 3, 4, 5, 6].map((sixth) => order[Math.floor(order.length * sixth / 6) - 1]);
        first.forEach(hand);
        await settle(0);
        if (performance.now() - from > 150) {
            // In the order of need. The browser builds as many at once as there are processor cores: some of them stay
            // free, or a shader that the game itself asks for would wait behind all of these.
            const room = Math.max(2, Math.round((navigator.hardwareConcurrency || 4) * 2 / 3));
            for (const index of order.filter((index) => !first.includes(index))) {
                hand(index);
                await settle(room - 1);
            }
            await settle(0);
        }
        gl.getExtension('WEBGL_lose_context')?.loseContext(); // its memory is free at once
    }
})();
