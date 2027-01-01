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
        const stream = new Blob([packed]).stream().pipeThrough(new DecompressionStream('gzip'));
        const {lines, texts, programs, pages} = await new Response(stream).json();
        // The one line that the engine writes by the limits of the graphics card.
        const lights = gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE) < 65536 ? 64 : 256;
        const words = lines.map((line) => line.replace(/^#define MAX_LIGHTS \d+$/, `#define MAX_LIGHTS ${lights}`));
        const shader = (type, text) => {
            const made = gl.createShader(type);
            gl.shaderSource(made, texts[text].map((line) => words[line]).join('\n'));
            gl.compileShader(made);
            return made;
        };

        let waiting = [];
        const settle = async (most) => {
            while (waiting.length > most && !gl.isContextLost()) {
                await new Promise((next) => setTimeout(next, 4));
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
        // In the order of need. The browser builds as many at once as there are processor cores: some of them stay free,
        // or a shader that the game itself asks for would wait behind all of these.
        const room = Math.max(2, Math.round((navigator.hardwareConcurrency || 4) * 2 / 3));
        for (const index of pages[page]) {
            const [vertex, fragment] = programs[index];
            const program = gl.createProgram();
            const parts = [shader(gl.VERTEX_SHADER, vertex), shader(gl.FRAGMENT_SHADER, fragment)];
            parts.forEach((part) => gl.attachShader(program, part));
            gl.linkProgram(program);
            gl.flush();
            waiting.push({program, parts});
            await settle(room - 1);
            if (gl.isContextLost()) return;
        }
        await settle(0);
        gl.getExtension('WEBGL_lose_context')?.loseContext(); // its memory is free at once
    }
})();
