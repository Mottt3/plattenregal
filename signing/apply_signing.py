"""Hängt die feste Signatur an das von Flutter erzeugte Android-Projekt an.

Der Schlüssel liegt verschlüsselt in signing/upload.jks.enc und wird im
Build mit dem GitHub-Secret KEYSTORE_PASS entschlüsselt.
"""
import pathlib
import sys

app = pathlib.Path("android/app")
kts = app / "build.gradle.kts"
groovy = app / "build.gradle"

if kts.exists():
    f = kts
    block = """
    signingConfigs {
        create("release") {
            storeFile = file("upload.jks")
            storePassword = System.getenv("KEYSTORE_PASS")
            keyAlias = "plattenregal"
            keyPassword = System.getenv("KEYSTORE_PASS")
        }
    }

    buildTypes {"""
    old_sign = 'signingConfig = signingConfigs.getByName("debug")'
    new_sign = 'signingConfig = signingConfigs.getByName("release")'
else:
    f = groovy
    block = """
    signingConfigs {
        release {
            storeFile file("upload.jks")
            storePassword System.getenv("KEYSTORE_PASS")
            keyAlias "plattenregal"
            keyPassword System.getenv("KEYSTORE_PASS")
        }
    }

    buildTypes {"""
    old_sign = "signingConfig signingConfigs.debug"
    new_sign = "signingConfig signingConfigs.release"

s = f.read_text()
if "buildTypes {" not in s or old_sign not in s:
    sys.exit(f"Unerwarteter Aufbau von {f}, Signatur konnte nicht eingesetzt werden")
s = s.replace("\n    buildTypes {", block, 1).replace(old_sign, new_sign)
f.write_text(s)
print(f"Feste Signatur in {f} eingesetzt")
