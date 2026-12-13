# SQLcl replay

This Stageshow scene presents a verified DB Assistant investigation in two SQLcl sessions. The terminal output is a localized excerpt. The database returned complete JSON responses after each call. The typed DBA commands illustrate the public review procedure. The verification DBA used equivalent review SQL against an isolated catalog. The 60-second measurement is condensed on screen. Each runtime call uses the registered name `DB_ASSISTANT_V1`. The operator types the question, assigns the function return to `:outputs`, then types `PRINT outputs`. The input annotations summarize the PL/SQL blocks in the [runnable walkthrough](../../README.md#run-the-question-and-the-follow-up). The screen presents fields decoded from the returned `$.result` string.

## Replay data

[evidence.json](evidence.json) contains the two pending responses, the measurement and the follow-up. The first two calls return `PARTIAL`, first with requests 21 and 22, then with just 22. The successful measurement supplies the five aliases, times and counts. The final response cites `HISTORY` with zero new calls. Its per-run estimates divide each row’s elapsed-time increase by its positive execution-count increase. The [verification notes](../../README.md#what-the-verified-run-returned) include the corresponding observations.

## Render

Use the [Stageshow playground at revision 8020574](https://github.com/benjitaylor/skills/tree/802057409787133703c56001080169e347305572/stageshow), Chrome and FFmpeg with libx264. Copy this directory into the playground checkout as `examples/sqlcl-replay/` before starting Vite. From the Stageshow root run `npm install` and `npm run dev`. In another terminal in the same root, run the following commands with an output directory of your choice.

```sh
node examples/sqlcl-replay/render.mjs en ./export
node examples/sqlcl-replay/render.mjs ko ./export
```

Set `STAGESHOW_URL` if the playground uses a URL other than `http://127.0.0.1:5173/`. Set `FFMPEG` to an executable path if needed. Open `/?capture=sqlcl-replay&lang=ko` in the playground for normal playback. The MP4 is 35 seconds at 1920 × 1080 and 30 fps. The two looping GIF layouts share a 16-second edit. GitHub's mobile preview uses the compact layout at 480 px and below.

## Visual review

The Stageshow `hero-demo` terminal informed the foreground DBA window. The main window keeps the typed commands in its scrollback. The Enter indicator has its own space so submitting a question preserves its line breaks. The 390 px layout reflows the SQL and keeps the full stored name visible during execution.

Review at 640 and 390 px covered both languages. It checked that each of the four calls uses the literal stored name, each response appears after its own `PRINT outputs`, and the ranking shows five rows. The follow-up passes the previous measurement into `conversation_context`. Its response compares estimated milliseconds per run for A and B and shows zero new tool calls.

The column approvals and row values are from the 05:32 UTC verification. In a separate live run at 08:39 UTC, the Korean README commands used the already approved columns. They returned five rows in a 60.739-second measurement with one tool call, then cited the same interval with `HISTORY` and zero new calls.

Both poster layouts passed the Stageshow gate. The real-time motion check reported one sampling gap over 27 ms and left that interval unjudged. The exported media were checked separately. Both MP4s decoded through all 1,050 frames, and six encoded moments per language were compared with their source frames. Browser playback, seeking and responsive GIF selection passed at 390 and 810 px. Each looping GIF has 200 frames and runs for 16 seconds.
