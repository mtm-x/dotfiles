"""In-process Kitty kitten for prompt jumping across shell (OSC 133) and AI CLIs."""

from typing import Any
from kittens.tui.handler import result_handler

AI_CLIS = ('claude', 'agy', 'antigravity', 'codex', 'gemini')
PROMPT_REGEX = r'^ *[❯›>] '


def main(args: list[str]) -> str:
    return ''


def _is_ai_cli_running(window: Any) -> bool:
    for proc in window.child.foreground_processes:
        cmdline = proc.get('cmdline') or ()
        for arg in cmdline:
            base = arg.rsplit('/', 1)[-1].lower()
            if any(name in base for name in AI_CLIS):
                return True
    return False


@result_handler(no_ui=True)
def handle_result(args: list[str], answer: Any, target_window_id: int, boss: Any) -> None:
    w = boss.window_id_map.get(target_window_id)
    if w is None:
        return

    is_prev = len(args) < 2 or args[1] != 'next'

    if not w.screen.is_main_linebuf():
        w.send_key('ctrl+z' if is_prev else 'ctrl+x')
        return

    if _is_ai_cli_running(w):
        w.set_marker(('regex', '1', PROMPT_REGEX))
        w.scroll_to_mark(prev=is_prev, mark=1)
        w.remove_marker()
    else:
        w.scroll_to_prompt(-1 if is_prev else 1)
