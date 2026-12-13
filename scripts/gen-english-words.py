#!/usr/bin/env python3
"""한영 자동 모드(keyboard=2)가 쓰는 영어 단어 목록을 만든다.

출력: Sime/AutoSwitch/EnglishWordList.swift

입력:
- /usr/share/dict/words: macOS의 Webster's 2nd (public domain), 네 글자 이상만 쓴다.
- HaneulKeyboard의 curated 목록 (english_common: NGSL 1.2, CC BY-SA 4.0 /
  english_supplement: Apache-2.0). --haneul-dir로 받은 파일 폴더를 준다.
- 이 파일 안의 짧은 기능어와 기술 약어 목록.
- 한국어 글 폴더(--korean-corpus): 한글 어절을 두벌식 키로 풀어, 한국어와 겹치는
  영어 단어를 빼거나 문맥 판정 목록으로 옮기는 데만 쓴다. 글 자체는 출력에 들어가지 않는다.

두벌식으로 조합했을 때 낱자모가 남는 단어는 판정에서 늘 영어이므로 목록에 넣지 않는다.
"""
import argparse
import pathlib
import re
import subprocess
import sys

KEYS = {'q': 'ㅂ', 'w': 'ㅈ', 'e': 'ㄷ', 'r': 'ㄱ', 't': 'ㅅ', 'y': 'ㅛ', 'u': 'ㅕ', 'i': 'ㅑ', 'o': 'ㅐ', 'p': 'ㅔ',
        'a': 'ㅁ', 's': 'ㄴ', 'd': 'ㅇ', 'f': 'ㄹ', 'g': 'ㅎ', 'h': 'ㅗ', 'j': 'ㅓ', 'k': 'ㅏ', 'l': 'ㅣ',
        'z': 'ㅋ', 'x': 'ㅌ', 'c': 'ㅊ', 'v': 'ㅍ', 'b': 'ㅠ', 'n': 'ㅜ', 'm': 'ㅡ',
        'Q': 'ㅃ', 'W': 'ㅉ', 'E': 'ㄸ', 'R': 'ㄲ', 'T': 'ㅆ', 'O': 'ㅒ', 'P': 'ㅖ'}
KEY_OF = {v: k for k, v in KEYS.items()}
CHO = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ'
JUNG = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ'
JONG = ['', 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', 'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ',
        'ㅅ', 'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ']
VV = {'ㅗㅏ': 'ㅘ', 'ㅗㅐ': 'ㅙ', 'ㅗㅣ': 'ㅚ', 'ㅜㅓ': 'ㅝ', 'ㅜㅔ': 'ㅞ', 'ㅜㅣ': 'ㅟ', 'ㅡㅣ': 'ㅢ'}
CC = {'ㄱㅅ': 'ㄳ', 'ㄴㅈ': 'ㄵ', 'ㄴㅎ': 'ㄶ', 'ㄹㄱ': 'ㄺ', 'ㄹㅁ': 'ㄻ', 'ㄹㅂ': 'ㄼ', 'ㄹㅅ': 'ㄽ', 'ㄹㅌ': 'ㄾ',
      'ㄹㅍ': 'ㄿ', 'ㄹㅎ': 'ㅀ', 'ㅂㅅ': 'ㅄ'}
CC_REV = {v: k for k, v in CC.items()}
VV_REV = {v: k for k, v in VV.items()}

SHORT_WORDS = """a about above after again all also am an and any are as at be been but by can could did do does
done down each even ever few for from get go goes going gone got had has have he her here him his how i if in into
is it its just let like many may me might more most much must my no nor not now of off oh ok okay on once one only
or other our out over own per same she should so some such than that the their them then there these they this
those to too two up us very was way we well were what when where which while who why will with would yes yet you
your""".split()

TECH_WORDS = """sh rm sys fmt fn cmd dir doc env cur sig tid sid pid cls src dst tmp cfg ctx req res err msg buf len
str int ptr ref obj arg args param util lib bin etc var usr opt dev api cli url uri sdk ssh git npm pnpm nix brew tsx
jsx css html json yaml toml md txt pdf png svg sql db ui ux id ids io os ok vim nvim emacs tmux zsh bash fish kanata
espanso todo wip nit pr prs ci cd""".split()

# 흔한 한국어 어절이나 자모 표현과 키가 같은 명령과 단어. 영어 목록에 넣지 않아 한글로 바꾼다.
# 명령으로 칠 때는 zsh, nvim, Emacs가 명령 키를 알려 바꾸지 않게 하고, 그 밖에서는 바꾸기 키로 되돌린다.
KOREAN_WORDS = {'rm', 'to', 'so', 'go', 'god', 'dir', 'cmd', 'cls', 'did', 'cp', 'du', 'gh', 'sh', 'dd', 'cc', 'fd'}

# 명령 이름을 모을 기본 폴더. 홈 아래 폴더(~/.local/bin, mise shims)는 개인 이름이 들어가 기본에서 뺀다.
COMMAND_DIRS = ['/bin', '/sbin', '/usr/bin', '/usr/sbin', '/opt/homebrew/bin']

PARTICLES = """은 는 이 가 을 를 에 의 로 으로 와 과 도 만 에서 에게 한테 까지 부터 보다 처럼 이나 나 랑 이랑 이라 라
이다 입니다 이에요 예요 이고 고 인데 이야 야 이면 면 으로는 로는 에는 에서는 에도 에서도 으로도 로도 뿐 까지는 부터는
이라고 라고 이라는 라는 에서의 으로의 로의 이지만 지만 같은 하고 이랑도 만큼 마다 밖에 조차 마저 이든 든 이요 요 이죠 죠
이니까 니까 인지 인가 이었다 였다""".split()


def compose(keys):
    """두벌식 조합 결과와, 낱자모 없이 완성 음절만 나왔는지를 돌려준다."""
    jamo = []
    for ch in keys:
        j = KEYS.get(ch) or KEYS.get(ch.lower())
        if j is None:
            return None, False
        jamo.append(j)
    out = []
    cho = jung = jong = ''

    def flush():
        nonlocal cho, jung, jong
        if cho and jung:
            out.append(chr(0xAC00 + CHO.index(cho) * 588 + JUNG.index(jung) * 28 + JONG.index(jong)))
        else:
            out.extend(x for x in (cho, jung) if x)
        cho = jung = jong = ''

    for j in jamo:
        if j in JUNG:
            if jong:
                keep, carry = '', jong
                if jong in CC_REV:
                    keep, carry = CC_REV[jong][0], CC_REV[jong][1]
                jong = keep
                flush()
                cho, jung = carry, j
            elif cho and not jung:
                jung = j
            elif jung and (jung + j) in VV:
                jung = VV[jung + j]
            else:
                flush()
                jung = j
            continue
        if not cho and not jung:
            cho = j
        elif cho and not jung:
            flush()
            cho = j
        elif not cho and jung:
            flush()
            cho = j
        elif not jong and j in JONG:
            jong = j
        elif jong and (jong + j) in CC:
            jong = CC[jong + j]
        else:
            flush()
            cho = j
    flush()
    text = ''.join(out)
    clean = not any(0x3131 <= ord(c) <= 0x318E for c in text)
    return text, clean


def keys_of(hangul):
    keys = []
    for ch in hangul:
        code = ord(ch) - 0xAC00
        if not 0 <= code <= 11171:
            return None
        cho, jung, jong = CHO[code // 588], JUNG[code % 588 // 28], JONG[code % 28]
        keys.append(KEY_OF[cho])
        keys.extend(KEY_OF[x] for x in VV_REV.get(jung, jung))
        if jong:
            keys.extend(KEY_OF[x] for x in CC_REV.get(jong, jong))
    return ''.join(keys)


def read_words(path):
    words = []
    for line in pathlib.Path(path).read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if line and not line.startswith('#') and re.fullmatch(r'[A-Za-z]+', line):
            words.append(line.lower())
    return words


def inflect(w):
    forms = {w, w + 's', w + 'es', w + 'ed', w + 'd', w + 'ing', w + 'er', w + 'ly'}
    if w.endswith('e'):
        forms.add(w[:-1] + 'ing')
    if w.endswith('y'):
        forms.add(w[:-1] + 'ies')
    return forms


def core_words(haneul_dir):
    """흔한 낱말(기능어, 기술 약어, HaneulKeyboard 목록)과 그 굴절형"""
    haneul = pathlib.Path(haneul_dir)
    curated = set(read_words(haneul / 'english_common.txt')) | set(read_words(haneul / 'english_supplement.txt'))
    core = set(SHORT_WORDS) | set(TECH_WORDS)
    for w in curated:
        core |= inflect(w)
    return core


def whole_word_list(core, particle_keys):
    """영어 단어 가운데 끝이 조사 키와 같은 것(mark = ma + 가, leaks = le + 만). 조사 분리를 하지 않는다.

    사전에는 굴절형이 없어(leak은 있고 leaks는 없다) 사전 낱말도 굴절형까지 본다. 다만 사전 낱말의
    굴절형이 흔한 낱말 뒤에 조사를 붙인 꼴로도 읽히면(praus = pr + 면, tableaus = table + 면) 흔한 쪽인
    조사 분리를 남긴다.
    """
    def ends_with_particle(w):
        return any(w[i:] in particle_keys for i in range(1, len(w)))

    whole = {w for w in core if ends_with_particle(w)}
    for w in {x for x in read_words('/usr/share/dict/words') if len(x) >= 3}:
        for form in inflect(w):
            if form in whole or not ends_with_particle(form):
                continue
            if form != w and any(form[:i] in core and form[i:] in particle_keys for i in range(1, len(form))):
                continue
            whole.add(form)
    return whole


def korean_frequency(corpus_dir):
    freq = {}
    files = [p for p in pathlib.Path(corpus_dir).rglob('*') if p.suffix in ('.md', '.org', '.txt')
             and 'private' not in p.name.lower()]
    if not files:
        sys.exit(f'한국어 글이 없습니다: {corpus_dir}')
    for p in files:
        for tok in re.findall(r'[가-힣]+', p.read_text(encoding='utf-8', errors='ignore')):
            freq[tok] = freq.get(tok, 0) + 1
    return freq


def zsh_names():
    """대화형 zsh의 alias와 함수 이름. 값은 읽지 않는다."""
    out = subprocess.run(['zsh', '-ic', 'print -l ${(k)aliases} ${(k)functions}'], stdin=subprocess.DEVNULL,
                         capture_output=True, text=True, timeout=30)
    if out.returncode != 0:
        sys.exit(f'zsh alias와 함수 이름을 읽지 못했다(exit {out.returncode}). --zsh 없이 돌리면 건너뛴다.')
    return {n for n in out.stdout.split() if re.fullmatch(r'[a-z]{2,}', n)}


def swift_literal(words):
    body = '\n'.join(sorted(words))
    return '#"""\n' + body + '\n"""#'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--haneul-dir', required=True, help='english_common.txt, english_supplement.txt가 있는 폴더')
    ap.add_argument('--korean-corpus', required=True, help='한국어 글(.md/.org/.txt)이 있는 폴더')
    ap.add_argument('--out', default='Sime/AutoSwitch/EnglishWordList.swift')
    ap.add_argument('--zsh', action='store_true',
                    help='대화형 zsh의 alias와 함수 이름도 모은다. 개인 이름이 목록에 들어가므로 공개 목록에는 쓰지 않는다')
    ap.add_argument('--command-dir', action='append', default=None,
                    help='명령 이름을 모을 폴더. 여러 번 줄 수 있다. 주지 않으면 시스템과 Homebrew의 bin 폴더를 본다')
    args = ap.parse_args()

    core = core_words(args.haneul_dir)
    broad = {w for w in read_words('/usr/share/dict/words') if len(w) >= 4}

    freq = korean_frequency(args.korean_corpus)
    korean_keys = {}
    for tok, n in freq.items():
        k = keys_of(tok)
        if k:
            korean_keys[k] = korean_keys.get(k, 0) + n

    english, collisions = set(), []
    for w in core | broad:
        if w in KOREAN_WORDS:
            continue
        text, clean = compose(w)
        if text is None:
            continue
        if not clean and not compose(w + 'dl')[1]:
            continue
        hits = korean_keys.get(w, 0)
        if hits >= 3:
            if w in core:
                collisions.append(f'{w}={text}:{hits}')
            continue
        if hits >= 1 and w not in core:
            continue
        english.add(w)

    # 셸 명령(su, vi, gpg)은 영어로 둔다. 흔한 한국어 어절과 같으면(du = 여) 한글로 둔다.
    korean_words = set(KOREAN_WORDS)
    command_dirs = args.command_dir or COMMAND_DIRS
    commands = set()
    for d in command_dirs:
        p = pathlib.Path(d).expanduser()
        if p.is_dir():
            commands |= {f.name for f in p.iterdir() if re.fullmatch(r'[a-z]{2,}', f.name)}
    if args.zsh:
        commands |= zsh_names()
    added_commands, korean_commands = 0, []
    for w in sorted(commands - english - korean_words):
        text, clean = compose(w)
        if text is None or not clean:
            continue
        if korean_keys.get(w, 0) >= 3:
            korean_commands.append(f'{w}={text}')
        else:
            english.add(w)
            added_commands += 1

    particle_keys = {keys_of(p) for p in PARTICLES}
    whole_words = whole_word_list(core, particle_keys)

    split_block = set()
    for tok in freq:
        k = keys_of(tok)
        if not k:
            continue
        for i in range(3, len(k)):
            if k[i:] in particle_keys and k[:i] in english:
                split_block.add(k[:i])

    out = pathlib.Path(args.out)
    out.write_text(
        '// scripts/gen-english-words.py가 만든 파일이다. 손으로 고치지 않는다.\n'
        '// 출처: /usr/share/dict/words (public domain), NGSL 1.2 (CC BY-SA 4.0,\n'
        '// Browne, Culligan & Phillips), HaneulKeyboard english_supplement (Apache-2.0).\n'
        f'// 명령 폴더: {" ".join(command_dirs)}. zsh 이름: {"넣음" if args.zsh else "안 넣음"}.\n'
        f'// 한국어 글: 어절 {len(freq)}종.\n\n'
        'enum EnglishWordList {\n'
        f'    /// 두벌식으로 완성 음절이 되는 영어 단어 {len(english)}개\n'
        f'    static let english = {swift_literal(english)}\n\n'
        f'    /// 한국어 어절의 앞부분과 같아 조사 분리에 쓰지 않는 단어 {len(split_block)}개\n'
        f'    static let splitBlock = {swift_literal(split_block)}\n\n'
        f'    /// 끝이 조사 키와 같지만 그 자체로 영어인 단어 {len(whole_words)}개\n'
        f'    static let wholeWords = {swift_literal(whole_words)}\n\n'
        f'    /// 영어 뒤에 붙여 치는 조사의 두벌식 키 {len(particle_keys)}개\n'
        f'    static let particleKeys = {swift_literal(particle_keys)}\n'
        '}\n', encoding='utf-8')
    print(f'english={len(english)} splitBlock={len(split_block)} wholeWords={len(whole_words)} -> {out}')
    print('흔한 한국어와 겹쳐 한글 쪽으로 둔 영어 단어: ' + ' '.join(sorted(collisions)))
    print(f'명령 이름 {added_commands}개를 영어로, 한국어와 겹치는 명령 {len(korean_commands)}개를 한글로: '
          + ' '.join(korean_commands))


if __name__ == '__main__':
    main()
