#!/usr/bin/env python3
"""Apply VYRA deep-link and media permission settings to generated native projects."""
from pathlib import Path
import plistlib
import sys
import xml.etree.ElementTree as ET

mode = sys.argv[1] if len(sys.argv) > 1 else ""
scheme = "com.gilestech.vyra"

if mode == "android":
    path = Path("android/app/src/main/AndroidManifest.xml")
    tree = ET.parse(path)
    root = tree.getroot()
    android_uri = "http://schemas.android.com/apk/res/android"
    android = "{" + android_uri + "}"
    # ElementTree otherwise rewrites android: attributes as ns0: attributes.
    # Flutter's embedding detector looks up the literal android:name/value keys.
    ET.register_namespace("android", android_uri)

    # WebRTC needs camera, microphone and network-state access.
    required_permissions = [
        "android.permission.CAMERA",
        "android.permission.RECORD_AUDIO",
        "android.permission.ACCESS_NETWORK_STATE",
        "android.permission.CHANGE_NETWORK_STATE",
        "android.permission.MODIFY_AUDIO_SETTINGS",
    ]
    existing_permissions = {
        node.get(android + "name") for node in root.findall("uses-permission")
    }
    for permission in required_permissions:
        if permission not in existing_permissions:
            node = ET.Element("uses-permission")
            node.set(android + "name", permission)
            root.insert(0, node)

    # Ensure release APKs can reach Supabase and other network services.
    internet_permission = next(
        (node for node in root.findall("uses-permission")
         if node.get(android + "name") == "android.permission.INTERNET"),
        None,
    )
    if internet_permission is None:
        internet_permission = ET.Element("uses-permission")
        internet_permission.set(android + "name", "android.permission.INTERNET")
        root.insert(0, internet_permission)

    app = root.find("application")
    if app is None:
        raise SystemExit("AndroidManifest.xml has no application element.")

    # Ensure the generated app uses Flutter's current Android embedding.
    if app.get(android + "name") == "io.flutter.app.FlutterApplication":
        app.set(android + "name", "${applicationName}")
    app.set(android + "label", "VYRA")

    embedding = next(
        (node for node in app.findall("meta-data")
         if node.get(android + "name") == "flutterEmbedding"),
        None,
    )
    if embedding is None:
        embedding = ET.SubElement(app, "meta-data")
        embedding.set(android + "name", "flutterEmbedding")
    embedding.set(android + "value", "2")

    activity = next(
        (node for node in root.findall(".//activity")
         if node.get(android + "name", "").endswith("MainActivity")),
        None,
    )
    if activity is None:
        raise SystemExit("Could not find the Android MainActivity.")
    exists = any(
        data.get(android + "scheme") == scheme
        and data.get(android + "host") == "login-callback"
        for intent in activity.findall("intent-filter")
        for data in intent.findall("data")
    )
    if not exists:
        intent = ET.SubElement(activity, "intent-filter")
        ET.SubElement(intent, "action", {android + "name": "android.intent.action.VIEW"})
        ET.SubElement(intent, "category", {android + "name": "android.intent.category.DEFAULT"})
        ET.SubElement(intent, "category", {android + "name": "android.intent.category.BROWSABLE"})
        ET.SubElement(intent, "data", {android + "scheme": scheme, android + "host": "login-callback"})
    tree.write(path, encoding="utf-8", xml_declaration=True)

elif mode == "ios":
    path = Path("ios/Runner/Info.plist")
    with path.open("rb") as file:
        data = plistlib.load(file)
    url_types = data.setdefault("CFBundleURLTypes", [])
    if not any(scheme in item.get("CFBundleURLSchemes", []) for item in url_types):
        url_types.append({
            "CFBundleTypeRole": "Editor",
            "CFBundleURLSchemes": [scheme],
        })
    data["CFBundleDisplayName"] = "VYRA"
    data["NSPhotoLibraryUsageDescription"] = "VYRA lets you choose photos and videos to share in your posts."
    data["NSCameraUsageDescription"] = "VYRA uses the camera for videos, live rooms and classes."
    data["NSMicrophoneUsageDescription"] = "VYRA uses the microphone for videos, live rooms and classes."
    with path.open("wb") as file:
        plistlib.dump(data, file)
else:
    raise SystemExit("Usage: configure_native_platforms.py android|ios")
