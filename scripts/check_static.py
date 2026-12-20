import ast
import io
import pathlib
import re
import subprocess
import sys
import tokenize

COMMENT_BUDGET = 32
APP_ONLY_SOURCES = {"Main.swift", "AppDelegate.swift", "SimeInputController.swift"}
problems = []


def tracked_and_new(*paths):
    out = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", *paths],
                         capture_output=True, text=True, check=True).stdout
    return sorted({p for p in out.split() if pathlib.Path(p).is_file()})


def swift_comment_lines(text):
    lines, in_block_string = [], False
    for number, line in enumerate(text.splitlines(), 1):
        if line.count('"""') % 2:
            in_block_string = not in_block_string
            continue
        if in_block_string:
            continue
        code = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
        if "//" in code or "/*" in code:
            lines.append((number, code.lstrip().startswith(("//", "/*"))))
    return lines


def python_comment_lines(text):
    lines = [(tok.start[0], tok.line.lstrip().startswith("#"))
             for tok in tokenize.generate_tokens(io.StringIO(text).readline)
             if tok.type == tokenize.COMMENT and not tok.string.startswith("#!")]
    for node in ast.walk(ast.parse(text)):
        if isinstance(node, (ast.Module, ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)) and ast.get_docstring(node) is not None:
            doc = node.body[0]
            lines += [(n, True) for n in range(doc.lineno, doc.end_lineno + 1)]
    return sorted(lines)


def shell_comment_lines(text):
    return [(n, True) for n, line in enumerate(text.splitlines(), 1)
            if re.match(r"\s*#(?!!)", line)]


def check_comments():
    count = 0
    for path in tracked_and_new("Sime", "SimeTests", "scripts", "check", "build.sh"):
        if path.endswith("EnglishWordList.swift"):
            continue
        if path.endswith(".swift"):
            reader = swift_comment_lines
        elif path.endswith(".py"):
            reader = python_comment_lines
        elif path.endswith((".sh", ".zsh")) or path in ("check", "build.sh"):
            reader = shell_comment_lines
        else:
            continue
        lines = reader(pathlib.Path(path).read_text(encoding="utf-8"))
        count += len(lines)
        whole = [n for n, alone in lines if alone]
        for a, b in zip(whole, whole[1:]):
            if b == a + 1:
                problems.append(f"{path}:{b}: 여러 줄 주석. 주석은 코드로 알 수 없는 지금의 이유 한 줄만 둔다")
    if count > COMMENT_BUDGET:
        problems.append(f"주석이 {count}줄로 상한 {COMMENT_BUDGET}줄을 넘는다. 하는 일은 이름과 코드로, "
                        "규칙은 테스트나 이 검사로, 경위는 커밋 메시지로 옮긴다")
    return count


def check_test_sources():
    text = pathlib.Path("Sime.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    section = text[text.index("/* Begin PBXSourcesBuildPhase section */"):text.index("/* End PBXSourcesBuildPhase section */")]
    phases = [set(re.findall(r"/\* (\S+\.swift) in Sources \*/", block)) for block in section.split("isa = PBXSourcesBuildPhase;")[1:]]
    app = next(p for p in phases if "SimeInputController.swift" in p)
    tests = next(p for p in phases if p is not app)
    missing, extra = app - APP_ONLY_SOURCES - tests, tests - app
    if missing or extra:
        problems.append("테스트 대상은 앱 소스를 직접 컴파일하므로, 앱 대상의 소스는 "
                        f"{sorted(APP_ONLY_SOURCES)} 말고 모두 테스트 대상에도 넣는다. 빠짐: {sorted(missing)}, 남음: {sorted(extra)}")


def check_no_sime_import():
    for path in tracked_and_new("SimeTests"):
        if not path.endswith(".swift"):
            continue
        for number, line in enumerate(pathlib.Path(path).read_text(encoding="utf-8").splitlines(), 1):
            if re.match(r"\s*(@\w+(\([^)]*\))?\s+)*import\s+(\w+\s+)?Sime\b", line):
                problems.append(f"{path}:{number}: 테스트 대상은 앱 소스를 직접 컴파일하므로 Sime 모듈을 import하면 빈 DerivedData에서 빌드가 깨진다")


def check_notification_names():
    swift = "\n".join(pathlib.Path(p).read_text(encoding="utf-8") for p in tracked_and_new("Sime") if p.endswith(".swift"))
    known = set(re.findall(r'static let (?:\w+Notification|testSuiteName) = "([^"]+)"', swift))
    for path in tracked_and_new("Sime", "SimeTests", "scripts", "docs", "README.md"):
        if path.endswith((".swift", ".png", ".tiff", ".svg")) or "xcassets" in path:
            continue
        text = pathlib.Path(path).read_text(encoding="utf-8", errors="replace")
        for name in sorted(set(re.findall(r"dev\.sunb\.inputmethod\.sime\.(?!plist\b)[a-z]+", text)) - known):
            problems.append(f"{path}: {name}는 Swift에 정의된 알림이나 설정 도메인이 아니다. 알려진 이름: {sorted(known)}")


def check_shell_variables():
    for path in tracked_and_new("Sime", "scripts", "check", "build.sh"):
        if not (path.endswith((".sh", ".zsh")) or path in ("check", "build.sh")):
            continue
        for number, line in enumerate(pathlib.Path(path).read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"\$[A-Za-z_][A-Za-z0-9_]*[^\x00-\x7f]", line):
                problems.append(f"{path}:{number}: 변수 바로 뒤에 한글이 오면 로케일에 따라 셸이 한글을 변수 이름으로 읽는다. ${{이름}}으로 감싼다")


comments = check_comments()
check_test_sources()
check_no_sime_import()
check_notification_names()
check_shell_variables()
for problem in problems:
    print(f"check: {problem}", file=sys.stderr)
if "--count" in sys.argv:
    print(comments)
sys.exit(1 if problems else 0)
