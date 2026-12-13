      - name: Force compileSdk and targetSdk to 37
        run: |
          python3 - << 'EOF'
          import glob, re

          for path in glob.glob("android/app/build.gradle*"):
              data = open(path, "r", encoding="utf-8").read()
              data = re.sub(r"compileSdk\s*=\s*[^\s\n\r;]+", "compileSdk = 37", data)
              data = re.sub(r"targetSdk\s*=\s*[^\s\n\r;]+", "targetSdk = 37", data)
              data = re.sub(r"compileSdkVersion\s+[^\s\n\r;]+", "compileSdkVersion 37", data)
              data = re.sub(r"targetSdkVersion\s+[^\s\n\r;]+", "targetSdkVersion 37", data)
              open(path, "w", encoding="utf-8").write(data)
              print("Updated:", path)
              for line in data.splitlines():
                  if "compileSdk" in line or "targetSdk" in line:
                      print(" ->", line)
          EOF
