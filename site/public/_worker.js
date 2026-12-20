// Runs on Cloudflare, only for the film (see _routes.json). Pages answers byte-range requests with the whole
// file, but Safari needs ranges to play a video and every browser needs them to seek.
export default {
  async fetch(request, env) {
    const whole = await env.ASSETS.fetch(new Request(request.url, { headers: { 'Accept-Encoding': 'identity' } }))
    if (whole.status !== 200) return whole
    const headers = new Headers(whole.headers)
    headers.set('Accept-Ranges', 'bytes')
    const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get('Range') ?? '')
    if (!range || range[0] === 'bytes=-') return new Response(whole.body, { headers })
    const bytes = await whole.arrayBuffer(), size = bytes.byteLength
    const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]))
    const end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1
    if (start > end) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } })
    headers.set('Content-Range', `bytes ${start}-${end}/${size}`)
    headers.set('Content-Length', String(end - start + 1))
    return new Response(bytes.slice(start, end + 1), { status: 206, headers })
  },
}
