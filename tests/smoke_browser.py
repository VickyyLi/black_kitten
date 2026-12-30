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


def check_manual_songcard(browser, base):
    pet = browser.new_page()
    pet.route("**/pet.html", lambda r: r.fulfill(path=ROOT / "desktop/pet.html"))
    pet.route("**/pocket.js", lambda r: r.fulfill(path=ROOT / "desktop/pocket.js"))
    pet.add_init_script("""window.requestAnimationFrame=()=>0;
        window.songEvents=[];
        window.webkit={messageHandlers:{headphoneSong:{postMessage:m=>songEvents.push(m)}}};""")
    pet.goto(base.rstrip("/") + "/pet.html")
    events = pet.evaluate("""() => {
        pet.trick('back');
        for(let i=1;i<=450;i++)frame(i*1000/60);
        return songEvents;
    }""")
    assert [event["scene"] for event in events] == ["idle", "off"]
    assert events[0]["round"] and events[0]["round"] != "off"
    pet.close()


def check(base, env):
    def send(source, event):
        subprocess.run([sys.executable, "desktop/desk_event.py", "--source", source], env=env,
                       cwd=ROOT, check=True, input=json.dumps(dict(session_id="local",
                       hook_event_name=event, prompt="never share me")).encode())

    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=shutil.which("chromium"))
        check_manual_songcard(browser, base)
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
        page.locator("#tryGifs button").last.click()
        # Even a sleeping pose must articulate between adjacent 60 Hz samples.
        assert page.evaluate("""() => {
            playing=false;advance(1);draw();
            const canvas=document.querySelector('canvas'),start=canvas.toDataURL();
            advance(1/60);draw();playing=true;
            return start!==canvas.toDataURL() && s.rig.loaf>.95;
        }""")
        # Tuck the paw first, then turn over without snapping out of the resting pose.
        # A job arriving during the back view must release the resting pose.
        assert page.evaluate("""() => {
            reset();s.auto=false;s.woke=-4;keepAwake();s.antic='home';advance(.8);
            playTrick('flop');advance(1.14);
            const tucked=s.rig.fore>.65 && s.rig.loaf>.95 && s.rig.turn<.05;
            advance(1.1);
            const back=s.rig.turn>.95;
            syncTasks([39],0);advance(.85);
            return tucked && back && Math.abs(s.rig.turn)<.01 && s.rig.loaf<.01 && s.rig.work>.95;
        }""")
        # Both turns and the loop seam keep the eyes closed until a job interrupts.
        assert page.evaluate("""() => {
            reset();s.auto=false;s.woke=-4;keepAwake();s.antic='home';advance(.8);
            playTrick('back');advance(.55);
            let left=false,right=false;
            for(let frame=0;frame<=cycles.back*60;frame++){
                if(s.rig.phones<.95 || s.rig.squint<.99)return false;
                left ||= s.rig.faceAngle<-.3;
                right ||= s.rig.faceAngle>.3;
                advance(1/60);
            }
            syncTasks([38],0);advance(.8);
            return left && right && s.rig.phones<.01 && s.rig.squint<.01 && s.rig.work>.95;
        }""")
        # A manually triggered trick must not drop the real job or its completion.
        assert page.evaluate("""() => {
            reset(); s.auto=false;syncTasks([37],0);advance(4);
            playTrick('leaf');advance(1.95);
            const jumped=s.rig.hop>1 && s.active[0]===37;
            syncTasks([],1);advance(0.25);
            return jumped && !s.trick && s.done===1 && s.end!==null && s.rig.hop<.02;
        }""")
        page.click("#extras")
        page.get_by_role("button", name="伸个懒腰").click()
        assert page.evaluate("""() => {
            playing=false;advance(1.4);
            const reach=s.rig.stretch>.95 && s.rig.loaf>.7 && s.rig.yawn>.9;
            advance(1.9);playing=true;
            return reach && s.rig.stretch<.01 && s.rig.loaf<.01;
        }""")
        page.locator("#tryMoves button").first.click()
        page.click("#catch")
        page.wait_for_function("s.breakScene !== null")
        page.click("canvas")
        page.wait_for_function("s.rig.alarm > 0.1")
        page.click("#theme")
        page.click("#listen")
        page.wait_for_function("document.querySelector('audio').currentTime > 0.1")
        page.click("#listen")
        assert page.evaluate("document.querySelector('audio').paused")
        page.set_input_files("#localTrack", ROOT / "desktop/Music/window.mp3")
        expect(page.locator("#tune")).to_have_text("window.mp3")
        page.wait_for_function("document.querySelector('audio').currentTime > 0.1")
        page.click("#restoreMusic")
        expect(page.locator("#tune")).to_have_text("窗边小憩")
        page.click("#listen")
        # Switching sources must leave exactly one player, even after a new search.
        page.route("https://itunes.apple.com/search?*", lambda route: route.fulfill(
            json={"results": [{"trackName": "稻香", "artistName": "周杰倫", "trackId": 1721460924}]},
            headers={"Access-Control-Allow-Origin": "*"}))
        for host in ["embed.music.apple.com", "player.bilibili.com", "music.163.com"]:
            page.route(f"https://{host}/**", lambda route: route.fulfill(body="player", content_type="text/html"))
        page.click("#library")
        for name in ["檐下听雨", "橘子汽水"]:
            page.locator("#choices button", has_text=name).click()
            expect(page.locator("#tune")).to_have_text(name)
            page.wait_for_function("!audio.paused && audio.currentTime > 0.1")
        page.click("[data-source=apple]")
        page.fill("#query", "稻香")
        page.press("#query", "Enter")
        expect(page.locator("#choices button")).to_have_count(1)
        page.click("#choices button")
        assert page.evaluate("audio.paused")
        assert page.get_attribute("#embed iframe","src").endswith("/song/1721460924")
        page.click("[data-source=netease]")
        page.fill("#query", "https://music.163.com/#/song?id=1938199")
        page.press("#query", "Enter")
        assert "id=1938199" in page.get_attribute("#embed iframe","src")
        page.click("[data-source=bili]")
        page.fill("#query", "BV1Cp4y1X7eN")
        page.press("#query", "Enter")
        expect(page.locator("#embed iframe")).to_have_count(1)
        assert "bvid=BV1Cp4y1X7eN" in page.get_attribute("#embed iframe","src")
        page.click("#stopStream")
        expect(page.locator("#embed iframe")).to_have_count(0)
        page.click("#closeLibrary")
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
