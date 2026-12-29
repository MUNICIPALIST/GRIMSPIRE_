"""Сборки для Linux и Mac: собрать последнюю сохранённую в git версию и выложить на сайт.

Запускай после release.py: тот выпускает только игру для Windows.

    python deploy/other_builds.py            собрать обе и выложить
    python deploy/other_builds.py linux      только одну (linux или mac)
    python deploy/other_builds.py --work D   где держать копию проекта

Обе сборки делаются в отдельной копии проекта: для Mac нужны текстуры ASTC, а с этой
настройкой в самой папке проекта редактор начал бы пересжимать всё. Копия остаётся
на месте: первый раз текстуры сжимаются около 20 минут, потом — только изменённые.
Среду с подменённой APPDATA не используй: Godot не найдёт шаблоны.
"""
import argparse, pathlib, re, sys, tarfile, tempfile, zipfile
from release import ROOT, WEB_DIR, godot, run, ssh, upload

FILES = {"linux": "GrimSpire-linux.tar.gz", "mac": "GrimSpire-mac.zip"}
ASTC = "textures/vram_compression/import_etc2_astc=true"


def git(project, *arguments):
    return run("git", "-C", project, *arguments, capture_output=True, text=True, encoding="utf-8").stdout


def refresh(project):
    """Приводит копию к сохранённой версии. Меняет только то, что изменилось в git:
    файлы *.import копия переписывает под ASTC, и если вернуть их все, сжатие пойдёт заново."""
    if not (project / ".git").exists():
        run("git", "clone", "-q", ROOT, project)
    git(project, "fetch", "-q", ROOT, "HEAD")
    names = git(project, "-c", "core.quotepath=off", "diff", "--name-status", "--no-renames", "-z", "HEAD", "FETCH_HEAD").split("\0")
    changed = []
    for kind, name in zip(names[::2], names[1::2]):
        if kind == "D":
            (project / name).unlink(missing_ok=True)
        else:
            changed.append(name)
    for i in range(0, len(changed), 100):
        git(project, "checkout", "FETCH_HEAD", "--", *changed[i:i + 100])
    git(project, "reset", "-q", "FETCH_HEAD")
    settings = project / "project.godot"
    text = settings.read_text("utf-8")
    if ASTC not in text:
        settings.write_text(text.replace("[rendering]\n", f"[rendering]\n\n{ASTC}\n", 1), "utf-8", newline="\n")
        assert ASTC in settings.read_text("utf-8")
    return re.search(r'config/version="([\d.]+)"', text)[1]


def build_linux(project, folder):
    exe = folder / "GrimSpire.x86_64"
    godot(project, "--export-release", "Linux", exe)
    def tidy(item):
        item.uid = item.gid = 0
        item.uname = item.gname = ""
        item.mode = 0o755 if item.name.endswith(".x86_64") else 0o644
        return item
    with tarfile.open(folder / FILES["linux"], "w:gz", compresslevel=6) as pack:
        for path in (project / "CREDITS.md", exe):
            pack.add(path, "GrimSpire/" + path.name, filter=tidy)


def build_mac(project, folder):
    target = folder / FILES["mac"]
    godot(project, "--export-release", "macOS", target)
    with zipfile.ZipFile(target) as pack:
        if pack.testzip() or not any("/Contents/MacOS/" in name for name in pack.namelist()):
            sys.exit("Архив для Mac битый, ничего не выложено.")


def main():
    parser = argparse.ArgumentParser(description="Сборки GrimSpire для Linux и Mac")
    parser.add_argument("only", nargs="?", choices=list(FILES))
    parser.add_argument("--work", type=pathlib.Path, default=pathlib.Path(tempfile.gettempdir()) / "grimspire-builds")
    options = parser.parse_args()
    project = options.work.resolve()
    version = refresh(project)
    print("Собираю", version, flush=True)
    godot(project, "--import")
    for kind in [options.only] if options.only else list(FILES):
        with tempfile.TemporaryDirectory(prefix="aizen-") as folder:
            folder = pathlib.Path(folder)
            {"linux": build_linux, "mac": build_mac}[kind](project, folder)
            print("Выкладываю", FILES[kind], flush=True)
            ssh(f"mkdir -p {WEB_DIR}/other; rm -f {WEB_DIR}/other/*")
            upload(f"{WEB_DIR}/other", folder / FILES[kind])
            # Подменяем готовым файлом разом: тот, кто качает прежний, докачает его целиком.
            ssh(f"cd {WEB_DIR}; mv other/{FILES[kind]} .; rmdir other")
        print("Готово:", kind, version, flush=True)


if __name__ == "__main__":
    main()
