#!/usr/bin/env python3
"""Sign builds with the project's persistent, trusted local development identity."""

import pathlib
import shlex
import shutil
import subprocess
import sys

project = pathlib.Path(__file__).resolve().parent.parent
signing = pathlib.Path.home() / "Library" / "Application Support" / "DesktopLivingRoom" / "Signing"
previous_location = project / ".build" / "signing"
if not signing.exists() and previous_location.is_dir():
    signing.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(previous_location), str(signing))
keychain = signing / "development.keychain-db"
password_file = signing / "password"
if not keychain.is_file() or not password_file.is_file():
    if keychain.exists() or password_file.exists():
        sys.exit("本机固定签名配置不完整，请恢复 DesktopLivingRoom/Signing 中的证书和密码文件。")
    print("使用临时本地签名。更新构建后，macOS 可能需要重新授权辅助功能。")
    subprocess.run(["codesign", "--force", "--deep", "--sign", "-", sys.argv[1]], check=True)
    subprocess.run(["codesign", "--verify", "--strict", sys.argv[1]], check=True)
    sys.exit(0)

password = password_file.read_text().strip()
unlock = subprocess.run(["security", "unlock-keychain", "-p", password, str(keychain)])
if unlock.returncode:
    print("固定签名钥匙串解锁失败，改用临时本地签名。更新构建后，macOS 可能需要重新授权辅助功能。")
    subprocess.run(["codesign", "--force", "--deep", "--sign", "-", sys.argv[1]], check=True)
    subprocess.run(["codesign", "--verify", "--strict", sys.argv[1]], check=True)
    sys.exit(0)
previous = shlex.split(subprocess.check_output(["security", "list-keychains", "-d", "user"], text=True))
try:
    search_list = list(dict.fromkeys(previous + [str(keychain)]))
    subprocess.run(["security", "list-keychains", "-d", "user", "-s", *search_list], check=True)
    subprocess.run([
        "codesign", "--force", "--deep", "--keychain", str(keychain),
        "--sign", "Desktop Living Room Local Development", sys.argv[1]
    ], check=True)
finally:
    subprocess.run(["security", "list-keychains", "-d", "user", "-s", *previous], check=True)

subprocess.run(["codesign", "--verify", "--strict", sys.argv[1]], check=True)
