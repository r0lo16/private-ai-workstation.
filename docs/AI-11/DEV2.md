# Private AI Workstation — 1.2.1-dev2

This development snapshot builds on EN 1.2 at `4f24349`. The original [EN 1.2 reference manifest](../../audit/reference.json) is historical. The detailed local audit is excluded from publication.

## AI-10 and AI-11

The controller assigns the engine and panel to a Windows Job Object, drains engine output without retaining raw logs, checks effective context at startup and separates operator requests from unexpected exits. Console stop requests use the ID printed by the matching controller. Keep Tray and AI-08 from the same build. Start manually only after confirming research is idle.

The first development build ran a Long session with 32,768 tokens confirmed at startup. After a Stop request, the controller returned code 1. Both listeners and the inference processes were gone. The failure cause remains unconfirmed.

Dev2 records the launch baseline, last reading, stable sample count, process cleanup and port results separately. The operator reported successful use. No saved shutdown report was reviewed to establish why the earlier failure happened. A controller crash before job attachment can still leave an unmanaged process. The latest report can be stale after a crash. See [shutdown diagnostics](../../src/AI-08/README.md#121-dev2-diagnostics).

## Validation scope

| Check | Result |
|---|---|
| Profile and server context assertions | 13 passed |
| Pester session and diagnostic tests | 18 passed |
| Compiled Tray stop decision combinations | 12 passed |
| PowerShell parser | 13 scripts passed |
| Controller to Tray report transfer | Synthetic report read successfully |
| Local build manifest and ZIP entries | 16 and 17 verified respectively |

Build from [source](../../src/) with [Build-Tray.ps1](../../Build-Tray.ps1). Rebuilt binaries and ZIP metadata may differ. The repository excludes local binaries, weights, credentials, conversation data and live diagnostic logs.

## AI-12 proposal

The local Qwen3.5-9B Q5_K_M GGUF declares a native context of 262,144 tokens, consistent with the [model card](https://huggingface.co/Qwen/Qwen3.5-9B). The controller exposes 8,192, 16,384 and 32,768. Capacity includes prompt, history and output budget.

A future, separately approved benchmark could compare 64K, 96K and 128K against Long. Record effective context, long-input retrieval accuracy, latency, throughput, peak VRAM, temperature and post-stop recovery. Keep the existing 512 MiB recovery tolerance. Treat larger profiles and alternative KV cache formats as hypotheses until measured. No AI-12 benchmark is included in this snapshot.
