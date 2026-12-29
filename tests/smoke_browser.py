"""Optional browser checks. Requires Playwright and a local Chromium installation."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]


def check(base, env):
    def send(source, event):
        subprocess.run([sys.executable, "desktop/desk_event.py", "--source", source], env=env,
                       cwd=ROOT, check=True, input=json.dumps(dict(session_id="local",
                       hook_event_name=event, prompt="never share me")).encode())

    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=shutil.which("chromium"))
        page = browser.new_page(device_scale_factor=2)
        page.set_default_timeout(10000)
        errors = []
        page.on("pageerror", lambda err: errors.append(str(err)))
        page.on("response", lambda res: errors.append(res.url) if res.status >= 400 else None)
        assert page.goto(base).ok
        expect(page.locator("#mode")).to_have_text("自动示范")
        page.click("#replay")
        page.click("#play")
        before = page.inner_text("#readout")
        page.click("#step")
        assert before != page.inner_text("#readout")
        page.click("#start")
        expect(page.locator("#busyCount")).to_have_text("1")
        page.click("#play")
        expect(page.locator("#phase")).to_contain_text("工作")
        assert page.evaluate("""() => {
            const c=document.querySelector('canvas');
            return c.getContext('2d').getImageData(0,0,c.width,c.height).data.some((x,i)=>i%4===3 && x>0)
        }""")
        page.click("#finish")
        expect(page.locator("#doneCount")).to_have_text("1")
        expect(page.locator("#phase")).to_contain_text("收尾")
        expect(page.locator("#finish")).to_be_disabled()
        expect(page.locator("#tryGifs button")).to_have_count(5)
        for button in page.locator("#tryGifs button").all():
            button.click()
        page.click("#extras")
        expect(page.locator("#tryMoves button")).to_have_count(3)
        page.locator("#tryMoves button").first.click()
        page.click("#catch")
        page.wait_for_function("s.breakScene !== null")
        page.click("canvas")
        page.click("#theme")
        page.click("#settingsButton")
        page.select_option("#player", "bili")
        page.click("#close")
        assert page.get_attribute("#openSong", "href").startswith("https://search.bilibili.com/all?keyword=")
        page.select_option("#music", "netease")
        assert page.get_attribute("#openSong","href").startswith("https://music.163.com/song?id=")
        page.select_option("#music", "apple")
        assert page.get_attribute("#openSong","href").startswith("https://music.apple.com/search?term=")
        page.click("#like")
        page.reload()
        expect(page.locator("#like")).to_have_attribute("aria-pressed","true")
        assert page.evaluate("document.documentElement.classList.contains('night')")
        title = page.inner_text("#song")
        page.click("#nextSong")
        assert title != page.inner_text("#song")
        page.click("#live")
        expect(page.locator("#jobs")).to_contain_text("已连接")
        send("codex", "UserPromptSubmit")
        send("agy", "UserPromptSubmit")
        expect(page.locator("#busyCount")).to_have_text("2")
        page.select_option("#filter", "codex")
        expect(page.locator("#busyCount")).to_have_text("1")
        expect(page.locator("#jobs")).to_contain_text("Codex")
        send("codex", "Stop")
        expect(page.locator("#doneCount")).to_have_text("1")
        expect(page.locator("#busyCount")).to_have_text("0")
        page.select_option("#filter", "agy")
        expect(page.locator("#busyCount")).to_have_text("1")
        send("agy", "Interrupt")
        expect(page.locator("#jobs")).to_contain_text("已停止")
        expect(page.locator("#doneCount")).to_have_text("0")
        page.click("#demo")
        for width in [1440,1024,900,768,660,390,320]:
            page.set_viewport_size(dict(width=width, height=820))
            page.wait_for_timeout(250)
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"),width
            assert page.evaluate("""() => {
                const c=document.querySelector('canvas'),stage=c.parentElement;
                return c.clientWidth<=stage.clientWidth && c.width<=stage.clientWidth*2
            }"""), width
            page.click("#zoom")
            assert page.locator("#studio").bounding_box()["height"]<=820
            page.keyboard.press("Escape")
        assert not errors, errors
        browser.close()
        print("Preview, live events, media, preferences and responsive layouts passed")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(os.environ, HOME=tmp, USERPROFILE=tmp)
        server = subprocess.Popen([sys.executable, "desktop/preview.py", "--port", "0"], cwd=ROOT,
                                  stdout=subprocess.PIPE, text=True, env=env, stderr=subprocess.DEVNULL)
        try:
            check(server.stdout.readline().split()[1], env)
        finally:
            server.terminate()
            server.wait(timeout=5)
            server.stdout.close()
