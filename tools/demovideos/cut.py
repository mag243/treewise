"""Cuts the demo videos' scenes out of XCTest's screen recordings (ADR 0158).

Each scene's test attaches a mark named like demovideo-explorer-light: when the test
and the scene started and ended, its window's frame, and the pictures to lay over it,
captions and a terminal, each with when it shows and where, and whether it fades. Its recording is the test's
screen recording. The scene becomes explorer-light.mp4, explorer-light-animated.webp,
an animated WebP for the README, and explorer-light.png, its first frame, for a poster.

XCTest's recording waits as long as the test does between two steps. The cut drops the
frames that hardly differ from the one before (ffmpeg's mpdecimate) and shortens each
still moment to at most STILL_LIMIT, which keeps the video brisk while each step still
shows, and rests at the end before the loop starts again.

The tour video for App Review (ADR 0179) is cut the same way from the iPad simulator's
recording, with --tour: an MP4 alone, whose marked rests stay whole, whose screen turns
dark while a caption is read, in the recording's own tones, and without a rest for a loop.

Usage: python3 -I cut.py [--tour] <attachments> <output folder>
The attachments folder holds a folder of each scene's exported attachments, each with
its manifest.json.
"""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

MARK_PREFIX = "demovideo-"
RECORDING_PREFIX = "Screen Recording"
OVERLAY_PREFIX = "demooverlay-"
# The longest a still moment lasts in the video, and the rest before the loop restarts.
STILL_LIMIT = 0.6
# How different a frame must be to count as a change, in mpdecimate's units: enough
# for a moving pointer, so a drag stays smooth.
CHANGE = "hi=768:lo=320:frac=0.1"
LOOP_REST = 1.5
# The tour's longest still moment outside the holds its mark names: what is read or
# looked at is a hold and stays whole, a wait for the app does not.
TOUR_STILL_LIMIT = 0.5
# How dark the screen turns while a caption is read, from 0 to 1. The mark says how long
# it takes to turn dark and light again, which goes slowly at both ends of the change.
DIM = 0.75
# The site's video: the recording's own pixels, twice the window's points, so text stays
# sharp on a Retina display; x264's constant rate factor, where higher is smaller, and
# its tuning for flat, drawn pictures.
VIDEO_FPS = 30
# XCTest's recording lifts the dark tones: a list's rows of 30 and 40 in a screenshot are
# 38 and 49 in it, and 243 and 253 are 245 and 255, about a gamma of 0.92. The cut
# undoes it on the luma, before the captions and pictures, which are drawn true.
RECORDING_GAMMA = 1.09
VIDEO_QUALITY = "20"
VIDEO_TUNE = "animation"
# The README's animated WebP, which GitHub shows as it shows a GIF: at twice the points
# it is shown at, so it is sharp on a Retina display, with fewer frames and img2webp's
# lossy quality from 0 to 100, as a GIF's 256 colours grey the window's translucent
# sidebar and its half size blurs the text.
ANIMATION_WIDTH = 1600
ANIMATION_FPS = 15
ANIMATION_QUALITY = "75"


def ffmpeg(*arguments: str) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", *arguments], check=True)


def video_size(recording: Path) -> tuple:
    """The recording's width and height in pixels, as ffmpeg's filters get its frames:
    turned as the recording's own rotation says."""
    output = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
         "stream=width,height:stream_side_data=rotation", "-of", "json", str(recording)],
        check=True, capture_output=True, text=True,
    ).stdout
    stream = json.loads(output)["streams"][0]
    width, height = stream["width"], stream["height"]
    rotation = next(
        (data["rotation"] for data in stream.get("side_data_list", []) if "rotation" in data),
        0,
    )
    return (height, width) if abs(rotation) % 180 == 90 else (width, height)


def crop_filter(mark: dict, scale: float) -> str:
    """The ffmpeg crop of the scene's window, in the recording's pixels, even-sized."""
    x, y, width, height = (round(value * scale) for value in mark["frame"])
    return f"crop={width // 2 * 2}:{height // 2 * 2}:{x}:{y}"


# The video holds the screen's sRGB tones and says so: a browser on the Mac shows a video
# marked with BT.709's curve, as the recording is, lighter than the page and its
# screenshots. The frames carry their marks through the filters, so the last filter
# sets them.
SRGB_MARKS = "setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv"
# The luma, in video range from 16 to 235, raised to RECORDING_GAMMA.
TRUE_TONES = (
    f"lutyuv=y='clip(16+219*pow(max(val-16,0)/219,{RECORDING_GAMMA}),16,235)'"
)


def overlay_chain(mark: dict, scale: float, pictures: dict, last: str) -> tuple:
    """The pictures to lay over the scene as ffmpeg inputs, and the filter that lays each
    over `last` while it shows, in the recording's pixels.

    A picture with a fade comes and goes softly: it is an input that lasts as long as it
    shows, moved to its start, and not a single frame switched on and off.
    """
    inputs, chain = [], []
    left, top = mark["frame"][0], mark["frame"][1]
    for index, overlay in enumerate(mark.get("overlays", [])):
        x, y, width, height = overlay["rect"]
        start, end = overlay["start"] - mark["start"], overlay["end"] - mark["start"]
        fade = min(overlay.get("fade", 0), (end - start) / 2)
        picture, laid = f"[p{index}]", f"[o{index}]"
        size = f"scale={round(width * scale)}:{round(height * scale)}"
        place = f"overlay=x={round((x - left) * scale)}:y={round((y - top) * scale)}"
        if fade > 0:
            inputs += ["-loop", "1", "-framerate", str(VIDEO_FPS), "-t", f"{end - start:.3f}"]
            size += (
                f",format=rgba,fade=t=in:st=0:d={fade:.3f}:alpha=1"
                f",fade=t=out:st={end - start - fade:.3f}:d={fade:.3f}:alpha=1"
                f",setpts=PTS+{start:.3f}/TB"
            )
            place += ":eof_action=pass"
        else:
            place += f":enable='between(t,{start:.3f},{end:.3f})'"
        inputs += ["-i", str(pictures[overlay["name"]])]
        chain.append(f"[{index + 1}:v]{size}{picture}")
        chain.append(f"{last}{picture}{place}{laid}")
        last = laid
    return inputs, chain, last


def eased(start: float, end: float, fade: float) -> str:
    """How dim the screen is at T, from 0 to 1, for a dim from `start` to `end`: up and
    down in `fade`, or in half the dim when it is shorter, slow at both ends."""
    fade = min(fade, (end - start) / 2)
    part = f"clip(min(T-{start:.3f},{end:.3f}-T)/{fade:.3f},0,1)"
    return f"pow({part},2)*(3-2*{part})"


def dim_chain(mark: dict, size: tuple, length: float) -> list:
    """The filters that turn [base] dark while the mark's dims last, as [dimmed]: black
    laid over it, as see-through as the moment asks, coming and going in the mark's dimFade. Dims
    that follow each other at once are one, so the screen does not flash between them."""
    dims, fade = [], mark.get("dimFade", 0)
    for start, end in sorted(mark.get("dims", [])):
        if dims and start - dims[-1][1] < fade:
            dims[-1][1] = end
        else:
            dims.append([start, end])
    if not dims:
        return ["[base]null[dimmed]"]
    ramps = "+".join(
        eased(start - mark["start"], end - mark["start"], fade) for start, end in dims
    )
    return [
        f"color=black:s=2x2:r={VIDEO_FPS}:d={length + 1:.3f},format=rgba,"
        f"geq=r=0:g=0:b=0:a='255*{DIM}*min(1,{ramps})',"
        f"scale={size[0]}:{size[1]}:flags=neighbor[dim]",
        "[base][dim]overlay=eof_action=pass[dimmed]",
    ]


def held(mark: dict) -> str:
    """The seconds a wait shares with the mark's holds, as terms of setpts' expression.

    A hold is a rest the walk asks to keep whole, such as on a step's result; its times
    count from the walk's start, as the cut's own.
    """
    terms = ""
    for start, end in mark.get("holds", []):
        first, last = start - mark["start"], end - mark["start"]
        terms += f"+max(0,min(T,{last:.3f})-max(PREV_INPTS*TB,{first:.3f}))"
    return terms


def cut(mark: dict, recording: Path, pictures: dict, output: Path, tour: bool) -> None:
    """Writes the scene's MP4, animated WebP and poster; of a tour, the MP4 alone."""
    start = mark["start"] - mark["testStart"]
    end = mark["end"] - mark["testStart"]
    width, height = video_size(recording)
    # The simulator's recording is of the iPad as it was held when the recording started:
    # a walk in landscape recorded upright is turned back, a quarter against the clock.
    turned = tour and height > width and mark["frame"][2] > mark["frame"][3]
    turn = "transpose=2," if turned else ""
    scale = (height if turned else width) / mark["screenWidth"]
    crop = crop_filter(mark, scale)
    size = tuple(int(side) for side in crop.removeprefix("crop=").split(":")[:2])
    dim = dim_chain(mark, size, end - start)
    inputs, chain, last = overlay_chain(mark, scale, pictures, "[dimmed]")
    # Each frame that changes follows the one before after its own wait, but at most
    # STILL_LIMIT and what the wait shares with the mark's holds.
    shorten = (
        f"mpdecimate={CHANGE},"
        "setpts='if(eq(N,0),0,PREV_OUTPTS+min(PTS-PREV_INPTS,"
        f"({TOUR_STILL_LIMIT if tour else STILL_LIMIT}{held(mark)})/TB))'"
    )
    tones = "null" if tour else TRUE_TONES
    rest = "" if tour else f"tpad=stop_mode=clone:stop_duration={LOOP_REST},"
    # The simulator's recording holds a frame only when the screen changes. A picture laid
    # over a still screen needs frames to show in, so the tour's recording is filled to
    # an even rate from its start, and the walk is cut out of that.
    window = ["-ss", f"{start:.3f}", "-to", f"{end:.3f}"]
    filled = ""
    if tour:
        window = []
        filled = (
            f"fps={VIDEO_FPS},trim=start={start:.3f}:end={end:.3f},setpts=PTS-STARTPTS,"
        )
    graph = ";".join(
        [f"[0:v]{filled}{turn}{crop},{tones}[base]", *dim, *chain,
         f"{last}{shorten},fps={VIDEO_FPS},{rest}{SRGB_MARKS}[out]"]
    )
    name = output / mark["scene"]
    ffmpeg(
        *window, "-i", str(recording), *inputs,
        "-filter_complex", graph, "-map", "[out]", "-an",
        "-c:v", "libx264", "-preset", "slow", "-tune", VIDEO_TUNE, "-crf", VIDEO_QUALITY,
        "-pix_fmt", "yuv420p", "-movflags", "+faststart", f"{name}.mp4",
    )
    if tour:
        size = Path(f"{name}.mp4").stat().st_size // 1024
        print(f"    {mark['scene']}: {duration(Path(f'{name}.mp4')):.1f} s, mp4 {size} KB")
        return
    animate(Path(f"{name}.mp4"), Path(f"{name}-animated.webp"))
    ffmpeg("-i", f"{name}.mp4", "-frames:v", "1", f"{name}.png")
    sizes = ", ".join(
        f"{label} {path.stat().st_size // 1024} KB"
        for label, path in (("mp4", Path(f"{name}.mp4")), ("webp", Path(f"{name}-animated.webp")))
    )
    print(f"    {mark['scene']}: {duration(Path(f'{name}.mp4')):.1f} s, {sizes}")


def animate(video: Path, animation: Path) -> None:
    """Writes `video` as an animated WebP that loops, through its frames as PNGs, as this
    ffmpeg has no WebP encoder."""
    with tempfile.TemporaryDirectory() as folder:
        ffmpeg(
            "-i", str(video),
            "-vf", f"fps={ANIMATION_FPS},scale={ANIMATION_WIDTH}:-1:flags=lanczos",
            f"{folder}/%04d.png",
        )
        frames = sorted(str(frame) for frame in Path(folder).glob("*.png"))
        subprocess.run(
            ["img2webp", "-loop", "0", "-lossy", "-q", ANIMATION_QUALITY, "-m", "4",
             "-d", str(round(1000 / ANIMATION_FPS)), *frames, "-o", str(animation)],
            check=True, capture_output=True,
        )


def duration(video: Path) -> float:
    output = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
         str(video)],
        check=True, capture_output=True, text=True,
    ).stdout
    return float(output.strip())


def scenes(manifest: Path) -> list:
    """Each scene's mark with its test's screen recording and the pictures to lay over it,
    by name, from one manifest."""
    found = []
    for test in json.loads(manifest.read_text()):
        mark, recording, pictures = None, None, {}
        for attachment in test.get("attachments", []):
            name = attachment.get("suggestedHumanReadableName", "")
            path = manifest.parent / attachment["exportedFileName"]
            if name.startswith(MARK_PREFIX):
                mark = json.loads(path.read_text())
            elif name.startswith(RECORDING_PREFIX):
                recording = path
            elif name.startswith(OVERLAY_PREFIX):
                # XCTest adds a number and an identifier to the name it was given.
                pictures[name.split("_")[0]] = path
        if mark and recording:
            found.append((mark, recording, pictures))
        elif mark:
            sys.exit(f"No screen recording of {mark['scene']}: run with the demo scheme.")
    return found


def main() -> None:
    arguments = [argument for argument in sys.argv[1:] if argument != "--tour"]
    tour = "--tour" in sys.argv[1:]
    exported, output = Path(arguments[0]), Path(arguments[1])
    count = 0
    for manifest in sorted(exported.glob("*/manifest.json")):
        for mark, recording, pictures in scenes(manifest):
            cut(mark, recording, pictures, output, tour)
            count += 1
    if count == 0:
        sys.exit("No scenes in the result bundles.")


if __name__ == "__main__":
    main()
