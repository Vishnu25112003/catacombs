"""TCP relay that delays both directions, like a mobile link: lag_tcp.py LISTEN TARGET SECONDS [mobile]
"mobile" is a phone on a so-so 4G signal: uneven delay, and a stop of a quarter to half a second every few seconds."""
import asyncio, random, sys
listen, target, secs = map(int, sys.argv[1:4])
mobile = len(sys.argv) > 4
random.seed(5)
async def pump(r, w):
    q, loop = asyncio.Queue(), asyncio.get_running_loop()
    async def out():
        while True:
            due, data = await q.get()
            await asyncio.sleep(max(0, due - loop.time()))
            if not data: return w.close()
            w.write(data)
    asyncio.create_task(out())
    stop = 0
    while True:
        try: data = await r.read(65535)
        except OSError: data = b""
        # Now and then a lost packet holds everything up, as TCP does.
        if mobile:
            if random.random() < .012: stop = loop.time() + random.uniform(.25, .5)
            due = max(stop, loop.time() + random.uniform(.03, .09))
        else: due = loop.time() + random.uniform(.03, .06) + (.15 if random.random() < .01 else 0)
        await q.put((due, data))
        if not data: return
async def link(r, w):
    r2, w2 = await asyncio.open_connection("127.0.0.1", target)
    await asyncio.gather(pump(r, w2), pump(r2, w))
async def main():
    async with await asyncio.start_server(link, "127.0.0.1", listen): await asyncio.sleep(secs)
asyncio.run(main())
