"""Bounded local TLS soak. Never connects to the public host."""
import asyncio, os, time, resource
from pathlib import Path
from test_online import TestServer, guest, send, until


async def trial(count):
    async with TestServer(limit=16) as server:
        peers = [await server.client() for _ in range(count)]
        for n, ws in enumerate(peers):
            await guest(ws, f"Bench{n}")
        pid = server.process.pid
        proc = Path(f"/proc/{pid}")
        def cpu():
            return sum(map(int, (proc/"stat").read_text().split()[13:15])) / os.sysconf("SC_CLK_TCK")
        async def drive(ws):
            for tick in range(100):
                await send(ws, "input", x=1 if tick%40<20 else -1,z=0,run=False,jump=False)
                await until(ws,"state",lambda s:len(s["players"])==count)
                await asyncio.sleep(.05)
        start, base = time.monotonic(), cpu()
        await asyncio.gather(*(drive(p) for p in peers))
        elapsed = time.monotonic()-start
        rss = int((proc/"status").read_text().split("VmRSS:")[1].split()[0])/1024
        print(f"{count} clients: {rss:.1f} MiB RSS, {(cpu()-base)*100/elapsed:.1f}% of a CPU, {100/elapsed:.1f} input Hz",flush=True)
        await asyncio.gather(*(p.close() for p in peers))


if __name__ == "__main__":
    for count in (4,8,16):
        asyncio.run(trial(count))
