import glob
import os
import re

for path in glob.glob("android/app/build.gradle*"):
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    content = re.sub(r"\bcompileSdk\s*=\s*[^\n\r;]+", "compileSdk = 37", content)
    content = re.sub(r"\bcompileSdkVersion\s+\S+", "compileSdkVersion 37", content)
    content = re.sub(r"\btargetSdk\s*=\s*[^\n\r;]+", "targetSdk = 37", content)
    content = re.sub(r"\btargetSdkVersion\s+\S+", "targetSdkVersion 37", content)

    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

    print("Patched:", path)
    for line in content.splitlines():
        if "compileSdk" in line or "targetSdk" in line:
            print(" ", line)

props_path = "android/gradle.properties"
if os.path.exists(props_path):
    with open(props_path, "r", encoding="utf-8") as f:
        props = f.read()
    if "android.suppressUnsupportedCompileSdk" not in props:
        props = props.rstrip() + "\nandroid.suppressUnsupportedCompileSdk=34\n"
        with open(props_path, "w", encoding="utf-8") as f:
            f.write(props)
        print("Updated:", props_path)
