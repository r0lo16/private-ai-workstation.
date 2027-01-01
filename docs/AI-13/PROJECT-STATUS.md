# Private AI Workstation 1.3.0-dev4

Development paused on 2027-01-01. Unsigned snapshot, no stable release. [Build and launch](../../README.md) · [Tray sources](../../src/) · [Offline tests](../../tests/) · [Long chats](../../LONG_CHAT_GUIDE.md)

## Changes since 1.2.1-dev2

- Manual Tray profiles now cover 8, 16, 32, 64, 96 and 128 Ki tokens. Long (32,768) remains the default. Ultra is experimental. Keep ResearchIdle, loopback authentication, SHA-256 verification and session cleanup enabled.
- Open WebUI can pass extracted PDF text directly to the chat. No embedding service is needed for this path. Four PDFs were tried manually. Extraction completeness and scanned documents were not validated.
- Thinking is off by default and selectable before launch. The usage indicator subtracts reported prompt and completion tokens once per response. It warns at 85%. Remaining capacity is an estimate for the next turn.

## AI-12 measurements

[Benchmark procedure](../../benchmarks/AI-12/README.md). RTX 5070 Ti 16 GB, Ryzen 7 5700X, 64 GB RAM, Qwen3.5-9B Q5_K_M, llama.cpp b13368, FP16 KV, no WebUI. One run per size with roughly 75% occupancy.

| Context | Input | Short tok/s | Long prefill tok/s | Long generation tok/s | Min free MiB | Peak °C | Peak W |
|---:|---:|---:|---:|---:|---:|---:|---:|
|32768|24605|107.94|5757.77|102.45|5383|49.47|236.60|
|65536|49175|113.67|5297.92|91.62|4343|53.39|242.16|
|98304|73759|113.79|4890.89|84.13|3287|60.36|248.89|
|131072|98329|107.68|4529.29|76.89|2230|63.96|260.36|

All four runs passed three-key retrieval, port release and VRAM recovery. Ultra left only 182 MiB above the 2048 MiB reserve. Input length varied with context size. These results do not establish full-window accuracy or WebUI stability.

## Verification and remaining work

Offline checks passed (32 Pester, 19 profile checks, 6 Python tests). No inference was started during closeout. Before a stable release, repeat extended sessions with WebUI, monitor VRAM under competing desktop load and test controller failure during child process startup.

[AI-13 prompt](../../benchmarks/AI-13/Test-A2-Prompt.txt) and [grading notes](../../benchmarks/AI-13/Test-A2-Klucz.md) document a separate reasoning exercise. The generated example failed its own success-path test because the expected selected_profile field was absent. Its extrapolation also counted three 32K steps from 128K to 256K instead of four. This exercise cannot establish a hallucination rate.
