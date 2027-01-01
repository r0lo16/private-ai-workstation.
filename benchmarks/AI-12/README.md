# AI-12 · Extended context benchmark

Run from the repository root with PowerShell 7.5+ x64. Keep the matching dev2 source tree. No changes to the Tray profiles, WebUI data or research software are needed.

## Read-only checks

```powershell
Invoke-Pester .\benchmarks\AI-12
.\benchmarks\AI-12\Invoke-ContextBenchmark.ps1 -Profile 32K
```

The preview checks the volume, project marker, configuration, b13368 runtime manifest, engine and GGUF hashes, ports and sensors. It reads the full model file. PLAN OK does not establish that the model fits in VRAM.

## One manual run

Only after confirming that research is idle and the previous session has ended cleanly, exit the idle Tray. Save work and keep other GPU workloads stable. Keep the console open through cleanup.

```powershell
.\benchmarks\AI-12\Invoke-ContextBenchmark.ps1 -Profile 32K -Apply -ResearchIdle
.\benchmarks\AI-12\Show-Results.ps1 | Format-List
```

The first command launches a real inference session and shuts down its own engine. No WebUI is started. Each invocation runs exactly one of 32K, 64K, 96K or 128K. ResearchIdle is a manual declaration. Use 32K as the baseline. Review results before manually selecting another size. No automatic retries or escalation.

## Method and interpretation

- One slot, FP16 key/value cache, localhost only, session key outside argv. Verify listener ownership, unauthenticated 401 and authenticated effective context before sending synthetic chat prompts.
- One short generation, one three-key retrieval probe, one long generation. The tokenizer calibrates the long input to about 75% of context. Reported usage is checked against the target. Retrieval requires the exact three keys in order. A failed answer is a quality result even if cleanup succeeds.
- HealthMs includes polling. ElapsedMs includes monitoring overhead and is not time to first token. Server throughput is optional. Missing timings stay null. These single-run observations are not medians. Repeat runs under similar conditions before comparing with other profiles. The synthetic repetition test cannot establish quality on real documents.
- Require 11,264 MiB free VRAM before launch. Abort on a sampled temperature of 80 C or more, less than 2,048 MiB free VRAM, less than 10 GiB available system RAM or failed telemetry. These are experimental margins. Device readings cover the whole GPU. Sampling is periodic and cannot catch every spike or guarantee protection during a blocked driver call.
- Normal cleanup requires engine exit, an empty Job Object, free ports and three consecutive samples within 512 MiB of baseline or higher. There is a short gap between process creation and job attachment. A forced controller exit may prevent reporting.
- Reports are created under the ignored artifacts/AI-12 folder. Check Phase, RunAndCleanupOK, Retrieval and Recovery separately. A failure before launch can leave no report. If any safety check fails, keep research paused and verify processes, ports and GPU independently. Do not stop unrelated applications by PID or port.
