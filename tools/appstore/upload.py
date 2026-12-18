#!/usr/bin/env python3
"""Uploads the iOS app's listing to App Store Connect (ADR 0118, 0145): listing.md's text
and the screenshots of the iPad, the iPhone and the iPhone Duo, to the version being
prepared. The screenshots go through the app's asset library; --sets sends the iPad's
and the iPhone's to the screenshot sets Apple has deprecated instead. Also the artwork
of the product page's header and of the search result (ADR 0174), and for App Review
the notes of listing.md with the tour video as their attachment (ADR 0179). Owner only:
it needs the API key in ~/.config/treewise, and writes to the App Store listing.

    python3 tools/appstore/upload.py metadata --dry-run      # what would change, sending nothing
    python3 tools/appstore/upload.py metadata                # with App Review's notes and video
    python3 tools/appstore/upload.py screenshots [--locale nl-NL] [--device iphone] [--sets]
    python3 tools/appstore/upload.py artwork [--locale nl-NL]
    python3 tools/appstore/upload.py all
    python3 tools/appstore/upload.py placements [--raw]      # reads only: what the asset library takes
    python3 tools/appstore/upload.py prune --dry-run         # the library's images no page places; without --dry-run it deletes them

A dry run reads App Store Connect and prints every write it would make. Builds are
uploaded from Xcode; the version being prepared is the one in "Prepare for Submission".
"""

import argparse
import hashlib
import json
import re
import struct
import sys
import time
from dataclasses import dataclass
from pathlib import Path

import asc
import listing

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "Treewise.xcodeproj" / "project.pbxproj"
BUNDLE_ID = "me.m-domain.treewise"
SCREENSHOTS = ROOT / "build" / "appstore" / "screenshots"
ARTWORK = ROOT / "build" / "appstore" / "artwork"
REVIEW_VIDEO = ROOT / "build" / "reviewvideo" / "tour.mp4"


@dataclass(frozen=True)
class Device:
    """A device's screenshots: their slot of the screenshot sets, none where there is
    none, their group in the asset library, and the sizes Apple takes, in either
    orientation."""

    display_type: str | None
    group: str
    sizes: frozenset


def sizes(*pairs: tuple[int, int]) -> frozenset:
    return frozenset(pairs) | frozenset((height, width) for width, height in pairs)


# Each device's screenshots are in their own folder, build/appstore/screenshots/<device>/.
DEVICES = {
    # The 13-inch iPad.
    "ipad": Device("APP_IPAD_PRO_3GEN_129", "IPAD_13_PROFILE", sizes((2064, 2752), (2048, 2732))),
    # The iPhone with Dynamic Island, medium display: the size Apple requires.
    "iphone": Device("APP_IPHONE_61", "IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE", sizes((1206, 2622), (1179, 2556))),
    # The iPhone Duo's outer and inner displays, which share a group: the outer ones first.
    "duo-outer": Device(None, "IPHONE_DUO_PROFILE", sizes((1398, 2034))),
    "duo-inner": Device(None, "IPHONE_DUO_PROFILE", sizes((2007, 2853))),
}
# Of an ISO date and time, the day; and as much of an id as tells two images of a day apart.
DAY_LENGTH = 10
ID_START = 8
# As much of a file's digest as tells two versions of an image apart.
DIGEST_START = 8
# App Store Connect's refusal to delete an image that was sent to App Review once.
SUBMITTED_BEFORE = "STATE_ERROR.ASSET_PREVIOUSLY_SUBMITTED_FOR_REVIEW"
# As many images as App Store Connect lists at once.
LIBRARY_PAGE = 200
SCREENSHOT_PLACEMENT = "APP_SCREENSHOT"
SCREENSHOT_CATEGORY = "APP_SCREENSHOTS_AND_PREVIEWS"
# Apple shows at most ten screenshots per slot.
MAX_SCREENSHOTS = 10
EDITABLE = "PREPARE_FOR_SUBMISSION,DEVELOPER_REJECTED,REJECTED,METADATA_REJECTED,INVALID_BINARY"
PROCESSING_WAIT = 180
PROCESSING_POLL = 3


@dataclass(frozen=True)
class Artwork:
    """One image of the artwork (ADR 0174): its file in a locale's folder, its size and
    where the App Store shows it."""

    file: str
    size: tuple[int, int]
    placement: str


ARTWORKS = (
    Artwork("header-3840x1646.png", (3840, 1646), "PRODUCT_PAGE_HEADER_ASSET"),
    Artwork("search-3840x2560.png", (3840, 2560), "APP_STORE_SEARCH_RESULTS_ASSET"),
)
ARTWORK_CATEGORY = "CREATIVE_ASSETS"
ARTWORK_FEATURE = "APP_STORE_VERSIONS"
# The App Stores an iPad and iPhone app's artwork is placed in.
ARTWORK_PLATFORMS = {"IPHONE_APP_STORE", "IPAD_APP_STORE", "ANY"}
# An image in the asset library can be placed from this state on.
PLACEABLE = {"PREPARE_FOR_SUBMISSION", "COMPLETE", "READY_FOR_REVIEW", "ACCEPTED", "APPROVED"}

VERSION_FIELDS = ("description", "keywords", "promotionalText", "whatsNew", "supportUrl", "marketingUrl")
INFO_FIELDS = ("subtitle", "privacyPolicyUrl")


def marketing_version() -> str:
    versions = set(re.findall(r"MARKETING_VERSION = ([0-9.]+);", PROJECT.read_text(encoding="utf-8")))
    if len(versions) != 1:
        sys.exit(f"MARKETING_VERSION is not one version in the project: {sorted(versions)}")
    return versions.pop()


def resource(kind: str, identifier: str, attributes: dict | None = None, **relationships: tuple[str, str]) -> dict:
    """A JSON:API body for the resource `kind`, with `identifier` empty for a new one."""
    data: dict = {"type": kind}
    if identifier:
        data["id"] = identifier
    if attributes:
        data["attributes"] = attributes
    if relationships:
        data["relationships"] = {
            name: {"data": {"type": other, "id": other_id}} for name, (other, other_id) in relationships.items()
        }
    return {"data": data}


def state_of(info: dict) -> str | None:
    return info["attributes"].get("state") or info["attributes"].get("appStoreState")


class Listing:
    """The app's records in App Store Connect that the listing is written to."""

    def __init__(self, client: asc.Client):
        self.client = client
        apps = client.get("/v1/apps", {"filter[bundleId]": BUNDLE_ID})["data"]
        if not apps:
            sys.exit(f"No app with the bundle ID {BUNDLE_ID} in App Store Connect.")
        self.app_id = apps[0]["id"]
        self.primary_locale = apps[0]["attributes"].get("primaryLocale", listing.LOCALES[0])
        versions = client.get(
            f"/v1/apps/{self.app_id}/appStoreVersions",
            {"filter[platform]": "IOS", "filter[appStoreState]": EDITABLE},
        )["data"]
        if len(versions) != 1:
            sys.exit(f"Expected one version being prepared in App Store Connect, found {len(versions)}.")
        self.version = versions[0]
        infos = client.get(f"/v1/apps/{self.app_id}/appInfos")["data"]
        # The app info being edited; an app on sale also has the one that is live.
        live = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO"}
        self.info = next(
            (info for info in infos if state_of(info) not in live),
            infos[0],
        )

    def localizations(self, relationship: str, kind: str, parent: tuple[str, str]) -> dict[str, dict]:
        """The localizations of the version or app info by locale, made for a missing locale."""
        path = f"/v1/{parent[0]}/{parent[1]}/{relationship}"
        found = {each["attributes"]["locale"]: each for each in self.client.get(path)["data"]}
        for locale in listing.LOCALES:
            if locale not in found:
                print(f"  add the locale {locale} ({kind})")
                made = self.client.write("POST", f"/v1/{kind}", resource(kind, "", {"locale": locale}, **{
                    "appStoreVersion" if parent[0] == "appStoreVersions" else "appInfo": parent
                }))
                found[locale] = made.get("data", {"id": f"<new {locale}>", "attributes": {}})
        return found

    def version_localizations(self) -> dict[str, dict]:
        return self.localizations(
            "appStoreVersionLocalizations", "appStoreVersionLocalizations", ("appStoreVersions", self.version["id"])
        )

    def info_localizations(self) -> dict[str, dict]:
        return self.localizations("appInfoLocalizations", "appInfoLocalizations", ("appInfos", self.info["id"]))


def changes(record: dict, wanted: dict[str, str], fields: tuple[str, ...]) -> dict[str, str]:
    current = record.get("attributes", {})
    return {field: wanted[field] for field in fields if field in wanted and (current.get(field) or "") != wanted[field]}


def review_detail(records: Listing) -> dict | None:
    """The version's record for App Review, none where it has not been made yet."""
    version = records.client.get(
        f"/v1/appStoreVersions/{records.version['id']}", {"include": "appStoreReviewDetail"}
    )
    details = [each for each in version.get("included", []) if each["type"] == "appStoreReviewDetails"]
    return details[0] if details else None


def wait_for_attachment(client: asc.Client, attachment_id: str, name: str) -> None:
    deadline = time.time() + PROCESSING_WAIT
    while time.time() < deadline:
        attributes = client.get(f"/v1/appStoreReviewAttachments/{attachment_id}")["data"]["attributes"]
        state = (attributes.get("assetDeliveryState") or {}).get("state")
        if state == "COMPLETE":
            print(f"    ✓ {name}")
            return
        if state == "FAILED":
            sys.exit(f"App Store Connect could not process {name}: {attributes['assetDeliveryState'].get('errors')}")
        time.sleep(PROCESSING_POLL)
    sys.exit(f"{name} was not processed within {PROCESSING_WAIT} seconds.")


def upload_review_video(client: asc.Client, detail_id: str, video: Path) -> None:
    """Attaches the tour video in place of the attachments that are there; left as it is
    where the same file is attached already. The others are removed once App Store Connect
    has taken the video, so a video it refuses leaves App Review what it had."""
    if not video.is_file():
        print(f"  video: none at {video}, left as it is")
        return
    data = video.read_bytes()
    checksum = hashlib.md5(data).hexdigest()
    # A record made in a dry run has no id yet, nor attachments.
    new = detail_id.startswith("<")
    attached = [] if new else client.get(f"/v1/appStoreReviewDetails/{detail_id}/appStoreReviewAttachments")["data"]
    if [each["attributes"].get("sourceFileChecksum") for each in attached] == [checksum]:
        print(f"  video: {video.name} unchanged")
        return
    print(f"  video: {video.name}, {len(data)} bytes, in place of {len(attached)} attached")
    reserved = client.write("POST", "/v1/appStoreReviewAttachments", resource(
        "appStoreReviewAttachments", "", {"fileName": video.name, "fileSize": len(data)},
        appStoreReviewDetail=("appStoreReviewDetails", detail_id),
    ))
    if not client.dry_run:
        attachment_id = reserved["data"]["id"]
        for operation in reserved["data"]["attributes"].get("uploadOperations", []):
            client.put_file_part(operation, data)
        client.write("PATCH", f"/v1/appStoreReviewAttachments/{attachment_id}", resource(
            "appStoreReviewAttachments", attachment_id, {"uploaded": True, "sourceFileChecksum": checksum}
        ))
        wait_for_attachment(client, attachment_id, video.name)
    for old in attached:
        client.write("DELETE", f"/v1/appStoreReviewAttachments/{old['id']}")


def upload_review(records: Listing, notes: str, video: Path) -> None:
    """Writes the notes for App Review and attaches the tour video (ADR 0179). The contact
    and the rest of the record stay as App Store Connect has them."""
    print("\n# App Review")
    client, detail = records.client, review_detail(records)
    if detail is None:
        print("  notes: new")
        made = client.write("POST", "/v1/appStoreReviewDetails", resource(
            "appStoreReviewDetails", "", {"notes": notes}, appStoreVersion=("appStoreVersions", records.version["id"])
        ))
        detail_id = made.get("data", {}).get("id", "<new review detail>")
    else:
        detail_id = detail["id"]
        changed = (detail["attributes"].get("notes") or "") != notes
        print(f"  notes: {'changed' if changed else 'unchanged'}")
        if changed:
            client.write("PATCH", f"/v1/appStoreReviewDetails/{detail_id}", resource(
                "appStoreReviewDetails", detail_id, {"notes": notes}
            ))
    upload_review_video(client, detail_id, video)


def upload_metadata(records: Listing, values: dict[str, dict[str, str]], version: str) -> None:
    client, current = records.client, records.version
    print("\n# The version")
    attributes = {}
    if current["attributes"].get("versionString") != version:
        attributes["versionString"] = version
    if current["attributes"].get("copyright") != values["copyright"][listing.LOCALES[0]]:
        attributes["copyright"] = values["copyright"][listing.LOCALES[0]]
    for name, value in attributes.items():
        print(f"  {name}: {current['attributes'].get(name)!r} → {value!r}")
    if attributes:
        client.write("PATCH", f"/v1/appStoreVersions/{current['id']}", resource("appStoreVersions", current["id"], attributes))
    else:
        print("  unchanged")
    for title, localizations, fields, kind in (
        ("The version's text", records.version_localizations, VERSION_FIELDS, "appStoreVersionLocalizations"),
        ("The app's info", records.info_localizations, INFO_FIELDS, "appInfoLocalizations"),
    ):
        print(f"\n# {title}")
        found = localizations()
        for locale in listing.LOCALES:
            wanted = {field: values[field][locale] for field in fields if values.get(field, {}).get(locale)}
            changed = changes(found[locale], wanted, fields)
            print(f"  {locale}: {', '.join(changed) or 'unchanged'}")
            if changed:
                record_id = found[locale]["id"]
                client.write("PATCH", f"/v1/{kind}/{record_id}", resource(kind, record_id, changed))


def png_size(path: Path) -> tuple[tuple[int, int], bool]:
    """Returns a PNG's width and height and whether it has an alpha channel."""
    header = path.read_bytes()[:33]
    if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        sys.exit(f"{path}: not a PNG")
    width, height, _, colour_type = struct.unpack(">IIBB", header[16:26])
    # Colour types 4 and 6 are grey and RGB with alpha, which App Store Connect refuses.
    return (width, height), colour_type in (4, 6)


def screenshots_of(device: str, locale: str, folder: Path) -> list[Path]:
    shots = sorted((folder / device / locale).glob("*.png"))
    accepted = DEVICES[device].sizes
    problems = []
    for shot in shots:
        size, alpha = png_size(shot)
        if size not in accepted:
            allowed = ", ".join(f"{width} × {height}" for width, height in sorted(accepted))
            problems.append(f"{shot.name}: {size[0]} × {size[1]}, not one of {allowed}")
        if alpha:
            problems.append(f"{shot.name}: has an alpha channel")
    if len(shots) > MAX_SCREENSHOTS:
        problems.append(f"{len(shots)} screenshots, at most {MAX_SCREENSHOTS}")
    if problems:
        sys.exit(f"Screenshots for {device}, {locale}:\n  " + "\n  ".join(problems))
    return shots


def upload_screenshot(client: asc.Client, set_id: str, shot: Path, locale: str) -> None:
    data = shot.read_bytes()
    name = f"{locale}-{shot.name}"
    reserved = client.write("POST", "/v1/appScreenshots", resource(
        "appScreenshots", "", {"fileName": name, "fileSize": len(data)}, appScreenshotSet=("appScreenshotSets", set_id)
    ))
    if client.dry_run:
        return
    shot_id = reserved["data"]["id"]
    for operation in reserved["data"]["attributes"].get("uploadOperations", []):
        client.put_file_part(operation, data)
    client.write("PATCH", f"/v1/appScreenshots/{shot_id}", resource(
        "appScreenshots", shot_id, {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}
    ))
    # The next upload waits until Apple has processed this one; screenshots uploaded while
    # an earlier one was still processing went missing from the set in velo-points.
    deadline = time.time() + PROCESSING_WAIT
    while time.time() < deadline:
        state = (client.get(f"/v1/appScreenshots/{shot_id}")["data"]["attributes"].get("assetDeliveryState") or {})
        if state.get("state") == "COMPLETE":
            print(f"    ✓ {name}")
            return
        if state.get("state") == "FAILED":
            sys.exit(f"App Store Connect could not process {name}: {state.get('errors')}")
        time.sleep(PROCESSING_POLL)
    sys.exit(f"{name} was not processed within {PROCESSING_WAIT} seconds.")


def upload_screenshots(
    credentials: tuple, dry_run: bool, locales: list[str], devices: list[str], folder: Path, sets: bool
) -> None:
    """Uploads each device's screenshots: to its screenshot set, or through the asset
    library, or with `sets` to its screenshot set where it has one."""
    print("\n# Screenshots")
    placed: dict[str, list[str]] = {}
    for device in devices:
        display_type = DEVICES[device].display_type
        if not sets or display_type is None:
            # A group's screenshots are replaced together, so every device of it comes along.
            group = DEVICES[device].group
            placed[group] = [each for each in DEVICES if DEVICES[each].group == group]
            continue
        print(f"  {device} ({display_type})")
        upload_device_screenshots(credentials, dry_run, locales, device, folder)
    for group, together in placed.items():
        print(f"  {', '.join(together)} ({group}, asset library)")
        place_screenshots(credentials, dry_run, locales, together, folder)


def check_screenshot_group(client: asc.Client, group: str, shots: list[Path]) -> None:
    """Stops unless App Store Connect's reference data places screenshots of these sizes
    in `group` on a version."""
    fields = "features,placementTypes,imageSpecs"
    data = client.get("/v1/appAssetLibraryRefData", {"fields[appAssetLibraryRefData]": fields})["data"]
    reference = (data[0] if isinstance(data, list) else data)["attributes"]
    allowed = {
        each
        for feature in reference.get("features", [])
        if feature.get("featureId") == ARTWORK_FEATURE
        for policy in feature.get("placementPolicies", [])
        if policy.get("placementType") == SCREENSHOT_PLACEMENT
        for limit in policy.get("groupLimits", [])
        for each in limit.get("groupIds", [])
    }
    if group not in allowed:
        sys.exit(f"App Store Connect places no {SCREENSHOT_PLACEMENT} in {group} on a version.")
    specs = {each["specId"]: each for each in reference.get("imageSpecs", [])}
    taken = [
        specs[spec]
        for kind in reference.get("placementTypes", [])
        if kind.get("placementTypeId") == SCREENSHOT_PLACEMENT
        for mapping in kind.get("specMappings", [])
        if mapping.get("placementGroupId") == group
        for spec in mapping.get("specs", [])
        if spec in specs
    ]
    for shot in shots:
        size, _ = png_size(shot)
        if not any(fits(spec, size) for spec in taken):
            sys.exit(f"{shot}: {group} takes no screenshot of {size[0]} × {size[1]}.")


def place_screenshots(
    credentials: tuple, dry_run: bool, locales: list[str], devices: list[str], folder: Path
) -> None:
    """Places the screenshots of devices that share a group on the version, through the
    app's asset library, in place of the ones in that group. An earlier upload of an
    image leaves the library once no page places it."""
    group = DEVICES[devices[0]].group
    shots = {
        locale: [shot for device in devices for shot in screenshots_of(device, locale, folder)]
        for locale in locales
    }
    if any(len(each) > MAX_SCREENSHOTS for each in shots.values()):
        sys.exit(f"{group}: more than {MAX_SCREENSHOTS} screenshots in a language.")
    first = Listing(asc.Client(credentials, dry_run))
    check_screenshot_group(first.client, group, [shot for each in shots.values() for shot in each])
    library = first.client.get(f"/v1/apps/{first.app_id}/assetLibrary")["data"]["id"]
    for locale in sorted(locales, key=lambda locale: locale == first.primary_locale):
        if not shots[locale]:
            print(f"  {locale}: no screenshots, left as it is")
            continue
        client = asc.Client(credentials, dry_run)
        localization = Listing(client).version_localizations()[locale]["id"]
        print(f"  {locale}: {len(shots[locale])} screenshots")
        # A locale added in a dry run has no record yet, nor placements.
        there = [] if localization.startswith("<") else client.get(
            f"/v1/appStoreVersionLocalizations/{localization}/placements",
            {"filter[placementType]": SCREENSHOT_PLACEMENT},
        )["data"]
        there = [old for old in there if old["attributes"].get("placementGroup") == group]
        names = {shot: f"{locale}-{shot.parent.parent.name}-{shot.name}" for shot in shots[locale]}
        kept = {shot: held_unchanged(client, library, shot, names[shot]) for shot in shots[locale]}
        if all(kept.values()) and len(there) == len(kept):
            print("    unchanged")
            continue
        # Every image is in the library before a placement goes, so a refused image leaves
        # the language's screenshots as they were.
        earlier: list[str] = []
        images = [
            kept[shot] or upload_library_image(client, library, shot, names[shot], SCREENSHOT_CATEGORY, earlier)
            for shot in shots[locale]
        ]
        for old in there:
            client.write("DELETE", f"/v1/appAssetLibraryPlacements/{old['id']}")
        for image_id in images:
            client.write("POST", "/v1/appAssetLibraryPlacements", resource(
                "appAssetLibraryPlacements", "", {"placementType": SCREENSHOT_PLACEMENT, "placementGroup": group},
                image=("appAssetLibraryImages", image_id or "<new image>"),
                appStoreVersionLocalization=("appStoreVersionLocalizations", localization),
            ))
        remove_unplaced(client, earlier)


def upload_device_screenshots(
    credentials: tuple, dry_run: bool, locales: list[str], device: str, folder: Path
) -> None:
    display_type = DEVICES[device].display_type
    shots = {locale: screenshots_of(device, locale, folder) for locale in locales}
    first = Listing(asc.Client(credentials, dry_run))
    # The primary locale last: in velo-points, its screenshots went missing when another
    # locale's were uploaded after them.
    order = sorted(locales, key=lambda locale: locale == first.primary_locale)
    for locale in order:
        if not shots[locale]:
            print(f"  {locale}: no screenshots in {folder / device / locale}, left as it is")
            continue
        # A fresh client and fresh records for each locale, as velo-points found that one
        # session uploading several locales put screenshots in the wrong locale.
        client = asc.Client(credentials, dry_run)
        localization = Listing(client).version_localizations()[locale]
        # A locale added in a dry run has no record yet, nor screenshot sets.
        new = localization["id"].startswith("<")
        sets = [] if new else client.get(f"/v1/appStoreVersionLocalizations/{localization['id']}/appScreenshotSets")["data"]
        # The filter on the display type is not to be trusted, so the sets are chosen here.
        sets = [each for each in sets if each["attributes"].get("screenshotDisplayType") == display_type]
        print(f"  {locale}: {len(shots[locale])} screenshots")
        if sets:
            set_id = sets[0]["id"]
            for old in client.get(f"/v1/appScreenshotSets/{set_id}/appScreenshots")["data"]:
                client.write("DELETE", f"/v1/appScreenshots/{old['id']}")
        else:
            made = client.write("POST", "/v1/appScreenshotSets", resource(
                "appScreenshotSets", "", {"screenshotDisplayType": display_type},
                appStoreVersionLocalization=("appStoreVersionLocalizations", localization["id"]),
            ))
            set_id = made.get("data", {}).get("id", "<new set>")
        for shot in shots[locale]:
            upload_screenshot(client, set_id, shot, locale)


def artwork_of(locale: str, folder: Path) -> dict[Artwork, Path]:
    """The locale's images that are there, each checked against its size."""
    found, problems = {}, []
    for artwork in ARTWORKS:
        path = folder / locale / artwork.file
        if not path.exists():
            continue
        size, alpha = png_size(path)
        if size != artwork.size:
            problems.append(f"{artwork.file}: {size[0]} × {size[1]}, not {artwork.size[0]} × {artwork.size[1]}")
        if alpha:
            problems.append(f"{artwork.file}: has an alpha channel")
        found[artwork] = path
    if problems:
        sys.exit(f"Artwork for {locale}:\n  " + "\n  ".join(problems))
    return found


def artwork_groups(client: asc.Client) -> dict[Artwork, list[str]]:
    """The placement groups each image goes in, read from App Store Connect's reference
    data, as Apple asks: the groups an App Store version allows at that place, of the
    iPhone's and the iPad's App Store, that take an image of that size."""
    fields = "features,placementTypes,imageSpecs,placementProfileGroups"
    data = client.get("/v1/appAssetLibraryRefData", {"fields[appAssetLibraryRefData]": fields})["data"]
    reference = (data[0] if isinstance(data, list) else data)["attributes"]
    platforms = {
        each["placementProfileGroupId"]: each.get("platform") for each in reference.get("placementProfileGroups", [])
    }
    policies = [
        policy
        for feature in reference.get("features", [])
        if feature.get("featureId") == ARTWORK_FEATURE
        for policy in feature.get("placementPolicies", [])
    ]
    groups = {}
    for artwork in ARTWORKS:
        width, height = artwork.size
        allowed = {
            group
            for policy in policies
            if policy.get("placementType") == artwork.placement
            for limit in policy.get("groupLimits", [])
            for group in limit.get("groupIds", [])
        }
        specs = {
            spec["specId"]
            for spec in reference.get("imageSpecs", [])
            if artwork.placement in spec.get("compatiblePlacementTypes", [])
            and spec["dimensions"]["minWidth"] <= width <= spec["dimensions"]["maxWidth"]
            and spec["dimensions"]["minHeight"] <= height <= spec["dimensions"]["maxHeight"]
        }
        kinds = [each for each in reference.get("placementTypes", []) if each["placementTypeId"] == artwork.placement]
        if kinds and ARTWORK_CATEGORY not in kinds[0].get("acceptsAssetCategories", []):
            sys.exit(f"{artwork.placement} does not take the category {ARTWORK_CATEGORY}.")
        groups[artwork] = [
            mapping["placementGroupId"]
            for kind in kinds
            for mapping in kind.get("specMappings", [])
            if specs & set(mapping.get("specs", []))
            and mapping["placementGroupId"] in allowed
            and platforms.get(mapping["placementGroupId"], "ANY") in ARTWORK_PLATFORMS
        ]
        if not groups[artwork]:
            sys.exit(f"App Store Connect takes no image of {width} × {height} as {artwork.placement} on a version.")
    return groups


def fits(spec: dict, size: tuple[int, int]) -> bool:
    limits = spec.get("dimensions", {})
    return (
        limits.get("minWidth", 0) <= size[0] <= limits.get("maxWidth", 0)
        and limits.get("minHeight", 0) <= size[1] <= limits.get("maxHeight", 0)
    )


def show_placements(client: asc.Client, raw: bool) -> None:
    """Prints where the asset library places images and which of Treewise's sizes each
    place takes, from App Store Connect's reference data. It reads only."""
    fields = "features,placementTypes,imageSpecs,placementProfileGroups"
    data = client.get("/v1/appAssetLibraryRefData", {"fields[appAssetLibraryRefData]": fields})["data"]
    reference = (data[0] if isinstance(data, list) else data)["attributes"]
    if raw:
        print(json.dumps(reference, indent=2, ensure_ascii=False))
        return
    ours = {
        f"{device} {width} × {height}": (width, height)
        for device, each in DEVICES.items()
        for width, height in sorted(each.sizes)
    }
    ours.update({artwork.file: artwork.size for artwork in ARTWORKS})
    platforms = {
        each.get("placementProfileGroupId"): each.get("platform") for each in reference.get("placementProfileGroups", [])
    }
    specs = {each.get("specId"): each for each in reference.get("imageSpecs", [])}
    for kind in reference.get("placementTypes", []):
        categories = ", ".join(kind.get("acceptsAssetCategories", []))
        print(f"\n{kind.get('placementTypeId')} ({categories})")
        for mapping in kind.get("specMappings", []):
            group = mapping.get("placementGroupId")
            print(f"  {group} ({platforms.get(group, 'any platform')})")
            for spec_id in mapping.get("specs", []):
                spec = specs.get(spec_id, {})
                limits = spec.get("dimensions", {})
                taken = [name for name, size in ours.items() if fits(spec, size)]
                print(
                    f"    {spec_id}: {limits.get('minWidth')}–{limits.get('maxWidth')} × "
                    f"{limits.get('minHeight')}–{limits.get('maxHeight')}"
                    + (f"  ← {', '.join(taken)}" if taken else "")
                )
    print("\n# Where an App Store version takes them")
    for feature in reference.get("features", []):
        for policy in feature.get("placementPolicies", []):
            groups = sorted({group for limit in policy.get("groupLimits", []) for group in limit.get("groupIds", [])})
            print(f"  {feature.get('featureId')}: {policy.get('placementType')} in {', '.join(groups)}")


def file_name_of(name: str, data: bytes) -> str:
    """The file name an image goes into the library with: `name` with the start of its
    bytes' digest before the extension, so the library tells whether it holds these bytes."""
    stem, dot, extension = name.rpartition(".")
    return f"{stem}-{hashlib.md5(data).hexdigest()[:DIGEST_START]}{dot}{extension}"


def held_unchanged(client: asc.Client, library: str, path: Path, name: str) -> str:
    """The id of the library's image called `name` when it holds the file's bytes, can be
    placed and a page places it; empty otherwise."""
    file_name = file_name_of(name, path.read_bytes())
    held = client.get(
        f"/v1/appAssetLibraries/{library}/images",
        {"filter[referenceName]": name, "fields[appAssetLibraryImages]": "referenceName,fileName,state"},
    )["data"]
    for image in held:
        attributes = image["attributes"]
        same = attributes.get("referenceName") == name and attributes.get("fileName") == file_name
        if same and attributes.get("state") in PLACEABLE:
            if client.get(f"/v1/appAssetLibraryImages/{image['id']}/placements")["data"]:
                return image["id"]
    return ""


def free_reference_name(client: asc.Client, library: str, name: str) -> list[str]:
    """Renames the library's images called `name`, as the library takes a reference name
    once: each gets the day it was added and the start of its id behind its name. Returns
    their ids: the earlier uploads of this image."""
    held = client.get(
        f"/v1/appAssetLibraries/{library}/images",
        {"filter[referenceName]": name, "fields[appAssetLibraryImages]": "referenceName,createdDate"},
    )["data"]
    earlier_ids = []
    for image in held:
        if image["attributes"].get("referenceName") != name:
            continue
        earlier_ids.append(image["id"])
        day = (image["attributes"].get("createdDate") or "")[:DAY_LENGTH]
        earlier = f"{name} ({day}, {image['id'][:ID_START]})"
        client.write("PATCH", f"/v1/appAssetLibraryImages/{image['id']}", resource(
            "appAssetLibraryImages", image["id"], {"referenceName": earlier}
        ))
    return earlier_ids


def remove_image(client: asc.Client, image_id: str) -> str:
    """Takes an image no page places out of the asset library: deletes it, or archives it
    where App Store Connect keeps it for having been sent to App Review. Returns how it
    went: "deleted", "archived", or the code of the refusal that leaves it there."""
    refusal = client.attempt("DELETE", f"/v1/appAssetLibraryImages/{image_id}")
    if not refusal:
        return "deleted"
    if refusal != SUBMITTED_BEFORE:
        return refusal
    refusal = client.attempt("PATCH", f"/v1/appAssetLibraryImages/{image_id}", resource(
        "appAssetLibraryImages", image_id, {"archived": True}
    ))
    return refusal or "archived"


def remove_unplaced(client: asc.Client, images: list[str]) -> None:
    """Removes those of `images` that no page places, so an image the uploader replaced
    does not stay in the asset library. One a page still shows is left."""
    for image_id in images:
        if client.dry_run:
            print(f"    [dry run] DELETE /v1/appAssetLibraryImages/{image_id} once no page places it")
        elif not client.get(f"/v1/appAssetLibraryImages/{image_id}/placements")["data"]:
            outcome = remove_image(client, image_id)
            if outcome not in ("deleted", "archived"):
                print(f"    the image it replaced stays in the library: {outcome}")


def prune_library(client: asc.Client, app_id: str) -> None:
    """Removes every image of the app's asset library that no page places, and names each
    with how it went. An image whose placements App Store Connect does not tell is left."""
    library = client.get(f"/v1/apps/{app_id}/assetLibrary")["data"]["id"]
    print("\n# Asset library: images no page places")
    page = client.get(f"/v1/appAssetLibraries/{library}/images", {
        "include": "placements", "limit": str(LIBRARY_PAGE), "limit[placements]": "1",
        "fields[appAssetLibraryImages]": "referenceName,fileName,category,createdDate,state,placements",
    })
    placed = 0
    outcomes: dict[str, int] = {}
    while page:
        for image in page["data"]:
            placements = image.get("relationships", {}).get("placements", {}).get("data")
            if placements is None or placements:
                placed += 1
                continue
            attributes = image["attributes"]
            name = attributes.get("referenceName") or attributes.get("fileName")
            outcome = remove_image(client, image["id"])
            outcomes[outcome] = outcomes.get(outcome, 0) + 1
            day = (attributes.get("createdDate") or "")[:DAY_LENGTH]
            print(f"  {name} ({attributes.get('category')}, {day}, {attributes.get('state')}): {outcome}")
        following = page.get("links", {}).get("next")
        page = client.get(following) if following else None
    summary = ", ".join(f"{count} {outcome}" for outcome, count in sorted(outcomes.items())) or "none"
    print(f"  without a place: {summary}; {placed} placed and left as they are")


def upload_library_image(
    client: asc.Client, library: str, path: Path, name: str, category: str, earlier: list[str]
) -> str:
    """Adds the image to the app's asset library, in `category`, and waits until it can be
    placed. Returns its id, empty in a dry run, and adds the earlier uploads of the image
    to `earlier`."""
    data = path.read_bytes()
    earlier.extend(free_reference_name(client, library, name))
    attributes = {
        "fileName": file_name_of(name, data), "fileSize": len(data), "category": category, "referenceName": name
    }
    reserved = client.write("POST", "/v1/appAssetLibraryImages", resource(
        "appAssetLibraryImages", "", attributes, assetLibrary=("appAssetLibraries", library)
    ))
    if client.dry_run:
        return ""
    image_id = reserved["data"]["id"]
    for operation in reserved["data"]["attributes"].get("uploadOperations", []):
        client.put_file_part(operation, data)
    client.write("PATCH", f"/v1/appAssetLibraryImages/{image_id}", resource(
        "appAssetLibraryImages", image_id, {"uploaded": True}
    ))
    deadline = time.time() + PROCESSING_WAIT
    while time.time() < deadline:
        attributes = client.get(f"/v1/appAssetLibraryImages/{image_id}")["data"]["attributes"]
        if attributes.get("state") in PLACEABLE:
            return image_id
        if attributes.get("state") == "FAILED":
            sys.exit(f"App Store Connect could not process {name}: {attributes.get('stateDetails')}")
        time.sleep(PROCESSING_POLL)
    sys.exit(f"{name} was not processed within {PROCESSING_WAIT} seconds.")


def upload_artwork(records: Listing, locales: list[str], folder: Path) -> None:
    """Places each locale's header and search result on the version, in place of the ones
    there. An earlier upload of an image leaves the asset library once no page places it."""
    print("\n# Artwork")
    images = {locale: artwork_of(locale, folder) for locale in locales}
    if not any(images.values()):
        print(f"  none in {folder}, left as it is")
        return
    client = records.client
    library = client.get(f"/v1/apps/{records.app_id}/assetLibrary")["data"]["id"]
    groups = artwork_groups(client)
    localizations = records.version_localizations()
    for locale in locales:
        if not images[locale]:
            print(f"  {locale}: none in {folder / locale}, left as it is")
            continue
        localization = localizations[locale]["id"]
        # A locale added in a dry run has no record yet, nor placements.
        new = localization.startswith("<")
        for artwork, path in images[locale].items():
            print(f"  {locale}: {artwork.file} → {artwork.placement} ({', '.join(groups[artwork])})")
            if held_unchanged(client, library, path, f"{locale}-{artwork.file}"):
                print("    unchanged")
                continue
            earlier: list[str] = []
            image_id = upload_library_image(
                client, library, path, f"{locale}-{artwork.file}", ARTWORK_CATEGORY, earlier
            )
            placed = [] if new else client.get(
                f"/v1/appStoreVersionLocalizations/{localization}/placements",
                {"filter[placementType]": artwork.placement},
            )["data"]
            for old in placed:
                client.write("DELETE", f"/v1/appAssetLibraryPlacements/{old['id']}")
            for group in groups[artwork]:
                body = resource(
                    "appAssetLibraryPlacements", "", {"placementType": artwork.placement, "placementGroup": group},
                    image=("appAssetLibraryImages", image_id or "<new image>"),
                    appStoreVersionLocalization=("appStoreVersionLocalizations", localization),
                )
                client.write("POST", "/v1/appAssetLibraryPlacements", body)
            remove_unplaced(client, earlier)


def main() -> int:
    # A line at a time, so a run whose output goes to a file shows how far it is.
    sys.stdout.reconfigure(line_buffering=True)
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("what", choices=("metadata", "screenshots", "artwork", "all", "placements", "prune"))
    parser.add_argument("--dry-run", action="store_true", help="read App Store Connect and print the writes")
    parser.add_argument("--locale", choices=listing.LOCALES, help="only this locale's screenshots and artwork")
    parser.add_argument("--device", choices=sorted(DEVICES), help="only this device's screenshots")
    parser.add_argument(
        "--screenshots", type=Path, default=SCREENSHOTS, help="a folder per device, then per locale, of PNGs"
    )
    parser.add_argument("--artwork", type=Path, default=ARTWORK, help="a folder per locale with the artwork's PNGs")
    parser.add_argument(
        "--sets", action="store_true", help="screenshots: to the deprecated screenshot sets, where a device has one"
    )
    parser.add_argument("--raw", action="store_true", help="placements: App Store Connect's reference data as it is")
    parser.add_argument("--video", type=Path, default=REVIEW_VIDEO, help="the tour video to attach for App Review")
    arguments = parser.parse_args()

    values = listing.read()
    problems = listing.check(values)
    if problems:
        sys.exit("listing.md is not ready:\n  " + "\n  ".join(problems))
    version = marketing_version()
    credentials = asc.load_credentials(asc.credentials_folder())
    client = asc.Client(credentials, arguments.dry_run)
    if arguments.what == "placements":
        show_placements(client, arguments.raw)
        return 0
    records = Listing(client)
    shown = records.version["attributes"]
    state = shown.get("appVersionState") or shown.get("appStoreState")
    dry_run = " — dry run" if arguments.dry_run else ""
    print(f"Treewise {version} → App Store Connect version {shown.get('versionString')} ({state}){dry_run}")
    if arguments.what == "prune":
        prune_library(client, records.app_id)
        return 0
    if arguments.what in ("metadata", "all"):
        upload_metadata(records, values, version)
        upload_review(records, values["reviewNotes"][listing.LOCALES[0]], arguments.video)
    locales = [arguments.locale] if arguments.locale else list(listing.LOCALES)
    if arguments.what in ("artwork", "all"):
        upload_artwork(records, locales, arguments.artwork)
    if arguments.what in ("screenshots", "all"):
        devices = [arguments.device] if arguments.device else list(DEVICES)
        upload_screenshots(
            credentials, arguments.dry_run, locales, devices, arguments.screenshots, arguments.sets
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
