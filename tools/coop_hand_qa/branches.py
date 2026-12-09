"""Additional seed-3 scenarios. Battle inputs go through the rendered viewport."""
from functools import lru_cache
import time


def card(w, ident):
    before = w.call("read")
    assert any(row[1] == ident and row[2] == "ready" for row in before["hand"])
    w.call("click_id", ident)
    w.until(lambda s: ident not in s["layers"]["view_ids"], f"played #{ident}")


def next_round(h,g):
    rd = h.call("read")["round"]
    deadline = time.monotonic() + 45
    while time.monotonic() < deadline:
        for w in (h,g):
            s = w.call("read")
            if s["round"] == rd and s["hand"] and s["hand"][0][2] == "discard":
                w.call("click_id", s["hand"][0][1])
            elif s["round"] == rd and s.get("pending") == "action":
                w.call("named","Action_skip")
            elif s["round"] == rd and s["end_enabled"] and not s["your_turn_ended"]:
                w.call("button", "结束出牌")
            elif s["stage"] == "over":
                raise AssertionError(("game ended",s["round"],s["logs"]))
        if all(w.state["round"] == rd+1 and w.state["stage"] == "planning" for w in (h,g)):
            return
    raise AssertionError(("next round",rd,h.state["action"],g.state["action"]))


def layout(h,g,record):
    g.call("window", 960,540)
    record(h,g,"01-narrow-100")
    g.call("font",150)
    record(h,g,"02-narrow-150")
    ident = 61
    for opening,flag,label in [("弹幕","chat","03-chat"),("暂停","pause","04-pause")]:
        g.call("button",opening)
        assert g.state["layers"][flag]
        record(h,g,label)
        if flag == "pause":
            g.call("pause_button","图鉴")
            assert g.state["layers"]["pause_page"] == "codex"
            record(h,g,"05-codex")
        g.call("click_id",ident)
        assert g.state["layers"]["view_ids"] == [61,38,30,43] and g.state["layers"]["seq"] == 0
        if flag == "chat":
            g.call("button","取消")
        else:
            g.call("key",4194305)
            g.call("pause_button","继续游戏")
        assert not g.state["layers"][flag]
    card(g,ident)
    h.until(lambda s:s["layers"]["seq"]==1,"restored input")
    record(h,g,"06-narrow-play")


def ai(h,g,record):
    record(h,g,"01-before")
    card(g,61)
    g.until(lambda s:s["pending"]=="action","guest owns head")
    card(h,80)
    record(h,g,"02-held")
    prior = h.state["layers"]["view_ids"]
    g.call("drop")
    h.until(lambda s:not s["seats"]["2"]["online"],"offline")
    h.call("shot","03-offline")
    g.call("shot","03-offline")
    time.sleep(42)
    h.until(lambda s:s["seats"]["2"]["takeover"] and s["pending"]=="action","AI resolved guest head",timeout=15)
    h.call("shot","04-takeover")
    assert h.state["layers"]["view_ids"] == prior
    h.call("named","Action_skip")
    h.call("button","结束出牌")
    h.until(lambda s:s["round"]==2,"AI and human finished",timeout=22)
    h.call("shot","05-ai-round2")
    assert h.state["layers"]["view_ids"][:len(prior)] == prior


def domain(h,g,record):
    record(h,g,"01-start")
    assert all(w.state["layers"]["shake_enabled"] for w in (h,g))
    for rd in range(2,12):
        # Fight the original slugs through normal action/target clicks. Leaving
        # both alive every round kills the 40-HP core before the T10 time wheel.
        for _ in range(18):
            for w in (h,g): w.call("read")
            if not h.state["enemies"]:
                break
            mover = next((w for w in (h,g) if any(c[2]=="ready" and c[0].startswith("♠") for c in w.state["hand"])),None)
            if not mover: break
            ident = next(c[1] for c in mover.state["hand"] if c[2]=="ready" and c[0].startswith("♠"))
            card(mover,ident)
            mover.until(lambda s:s["pending"]=="action","Platinum dispatch")
            if "攻击" in mover.state["buttons"]:
                mover.call("button","攻击")
                if mover.state["pending"] == "action": mover.until(lambda s:s["pending"]!="action","attack received")
                if mover.state["pending"]=="attackTarget":
                    actor_pos = next(row[2] for row in mover.state["fronts"] if row[0]==mover.state["actor"])
                    target = min(mover.state["enemies"],key=lambda row:abs(row[3]["x"]-actor_pos["x"]))
                    mover.call("map_item",target[3]["x"],target[3]["y"],target[1])
            else:
                mover.call("named","Action_skip")
            mover.until(lambda s:not s["queue"] or s["modal"]=="upgrade","attack resolved or dropped rewards")
            if mover.state["modal"] == "upgrade":
                mover.call("button","全部分配给随机角色")
                mover.until(lambda s:not s["queue"],"awards from enemy settled")
        next_round(h,g)
        record(h,g,f"round-{rd:02}")
        if h.state["layers"]["challenge"]:
            assert g.state["layers"]["challenge"]
            player = next(w for w in (h,g) if any(c[2]=="ready" for c in w.state["hand"]))
            before = player.state["layers"]
            ident = next(c[1] for c in player.state["hand"] if c[2]=="ready")
            card(player,ident)
            record(h,g,"domain-play")
            assert player.state["layers"]["view_ids"]==[i for i in before["view_ids"] if i!=ident]
            assert h.state["layers"]["seq"]==before["seq"]+1 and h.state["enemy_phases"]==9
            return
    raise AssertionError("No domain transition observed")


def empty(h,g,record):
    next_round(h,g)
    record(h,g,"01-before-chain")
    deck = [(w,i,face) for w in (h,g) for face,i,_ in w.state["hand"]]
    top = h.state["projected"]
    @lru_cache(None)
    def find(mask,suit,rank):
        if any(all(mask & (1<<j) for j,row in enumerate(deck) if row[0] is w) for w in (h,g)):
            return ()
        for j,(_,ident,face) in enumerate(deck):
            if not mask & (1<<j) and (face[0]==suit or face[1:]==rank):
                tail = find(mask | (1<<j),face[0],face[1:])
                if tail is not None: return (j,)+tail
        return None
    path = find(0,dict(S="♠",C="♣",H="♥",D="♦")[top["suit"]],str(top["rank"]) if top["rank"]!=1 else "A")
    assert path is not None
    for j in path:
        w,ident,_ = deck[j]
        card(w,ident)
    record(h,g,"02-empty")
    owner = next(w for w in (h,g) if not w.state["hand"])
    assert owner.state["layers"]["hint"]=="调度区为空"
    # The accepted queue still has real actions to resolve.
    next_round(h,g)
    record(h,g,"03-redraw")
    received = owner.state["layers"]["view_ids"]
    assert len(received)==5 and any("已满并清零，抽 1 张" in line for line in owner.state["full_log"])
    ident = next(c[1] for c in owner.state["hand"] if c[2]=="ready")
    card(owner,ident)
    record(h,g,"04-restored-play")


def run_branch(case,h,g,record):
    if case.startswith("overflow"):
        overflow(h,g,record,case)
        return
    if case.startswith("attack"):
        attack(h,g,record,case)
        return
    {"ai":ai,"layout":layout,"domain":domain,"empty":empty,"reward":reward}[case](h,g,record)


def attack(h,g,record,case):
    # Reproduce the actual roll-out at standard size with both clients recorded
    # AFTER the hit has animated, while the same seat snapshots are still current.
    if case=="attack-no-shake":
        for w in (h,g): w.call("shake",False)
    if case=="attack-tall":
        for w in (h,g): w.call("window",1280,1000)
    for w,ident in [(h,80),(g,61)]:
        card(w,ident)
        w.until(lambda s:s["pending"]=="action","opening actor")
        w.call("named","Action_skip")
        w.until(lambda s:not s["queue"],"opening queue empty")
    next_round(h,g)
    record(h,g,"01-round2")
    for w,ident in [(h,56),(g,93),(g,36)]:
        card(w,ident)
        w.until(lambda s:s["pending"]=="action","Platinum attack")
        w.call("button","攻击")
        w.until(lambda s:s["pending"]=="attackTarget","choose enemy")
        record(h,g,f"before-hit-{ident}")
        first_ready = next((row for row in h.state["hand"] if row[2]=="ready"),None)
        old_point = h.call("probe",first_ready[1])["last_hit"]["canvas"] if first_ready else None
        target = 2 if w is h else 7
        w.call("map_item",target,1,"源石虫")
        w.until(lambda s:not s["queue"],"hit applied")
        time.sleep(0.6)
        for peer in (h,g):
            s=peer.call("shot",f"after-hit-{ident}")
            print("after-hit",ident,peer.role,s["layers"]["view_ids"],s["layers"]["on_screen"],s["layers"]["fan_rect"],flush=True)
        # Stop at the first clipped hand to preserve state and both frames.
        missing = [peer for peer in (h,g) if peer.state["layers"]["view_ids"] and not peer.state["layers"]["on_screen"]]
        if missing:
            for peer in missing:
                ident = next((c[1] for c in peer.state["hand"] if c[2]=="ready"),None)
                if ident is not None: peer.call("probe",ident)
            if h in missing and old_point:
                prior=h.state["layers"]
                h.call("tap_visible_point",*old_point)
                assert h.state["layers"]["seq"]==prior["seq"] and h.state["layers"]["view_ids"]==prior["view_ids"]
                h.call("shot","tap-old-card-position")
            raise AssertionError("whole non-empty hand outside viewport: " + ",".join(peer.role for peer in missing))
        for peer in (h,g):
            q=peer.state["layers"]
            assert q["on_screen"] == q["model_ids"] == q["view_ids"]
            assert abs(q["layout_box"][3] - q["viewport_px"][1]) < 1
            assert q["shake_enabled"] == (case!="attack-no-shake")
        if case=="attack-v22" and ident==93:
            before=h.state["layers"]
            assert before["revision"]==22 and first_ready[1]==64
            card(h,64)
            record(h,g,"v22-host-plays-64")
            assert h.state["layers"]["seq"]==before["seq"]+1
            assert h.state["layers"]["view_ids"]==[i for i in before["view_ids"] if i!=64]
            return
    chosen = next(c[1] for c in h.state["hand"] if c[2]=="ready")
    before = h.state["layers"]["seq"]
    card(h,chosen)
    h.until(lambda s:s["layers"]["seq"]==before+1,"post-hit play accepted")
    record(h,g,"final-play")


def overflow(h,g,record,case):
    if case == "overflow-no-shake": h.call("shake",False)
    if case == "overflow-150":
        for w in (h,g): w.call("font",150)
    record(h,g,"01-opening")
    next_round(h,g)
    record(h,g,"02-round2")
    next_round(h,g)
    for label,scale in [("03-round3",150 if case=="overflow-150" else 100),("04-round3-large",150)]:
        for w in (h,g):
            w.call("font",scale)
            s = w.call("shot",label)
            print(label,w.role,s["layers"]["revision"],s["layers"]["fan_rect"],s["layers"]["end_rect"],flush=True)
    for w in (h,g):
        ready = next(c for c in w.state["hand"] if c[2]=="ready")
        w.call("probe",ready[1])
        s = w.call("shot","05-hit")
        print(w.role,s["last_hit"],flush=True)
        q=s["layers"]
        assert q["on_screen"]==q["view_ids"] and s["last_hit"]["control"]
        x,y,width,height=q["end_rect"]
        assert y>=0 and y+height<=q["viewport_px"][1]+1,(w.role,q["end_rect"],q["viewport_px"])
    prior = h.state["layers"]
    ident=next(c[1] for c in h.state["hand"] if c[2]=="ready")
    card(h,ident)
    record(h,g,"06-real-play")
    assert h.state["layers"]["seq"]==prior["seq"]+1
    h.call("button","结束出牌")
    h.until(lambda s:s["your_turn_ended"],"visible end button accepted")
    record(h,g,"07-real-end")


def reward(h,g,record):
    card(h,80)
    h.until(lambda s:s["pending"]=="action","host movement")
    h.call("button","移行")
    h.until(lambda s:s["pending"]=="moveTarget","host target choice")
    card(g,61)
    record(h,g,"01-target-and-tail")
    h.call("map_item",2,1,"移行目标")
    g.until(lambda s:s["pending"]=="action","guest dispatch")
    g.call("button","占领")
    g.until(lambda s:s["pending"]=="occupyTarget","select module")
    g.call("map_item",6,1,"传送模块")
    g.until(lambda s:s["pending"]=="coopTeleport","module destination")
    g.call("map_item",1,1,"传送落点")
    g.until(lambda s:not s["queue"],"module arrival")
    next_round(h,g)
    card(h,56)
    h.until(lambda s:s["pending"]=="action","host contribute")
    h.call("button","占领")
    h.until(lambda s:s["pending"]=="occupyTarget","host task options")
    h.call("map_item",2,1,"协作任务")
    h.until(lambda s:s["cooperative_tasks"][0][3]==1,"contribution 1/2")
    card(g,93)
    g.until(lambda s:s["pending"]=="action","guest movement")
    g.call("button","移行")
    g.until(lambda s:s["pending"]=="moveTarget","move target")
    g.call("map_item",2,1,"移行目标")
    g.until(lambda s:not s["queue"],"guest in task cell")
    card(g,36)
    g.until(lambda s:s["pending"]=="action","second contribution")
    g.call("button","占领")
    g.until(lambda s:s["pending"]=="occupyTarget","choose task")
    g.call("map_item",2,1,"协作任务")
    for w in (h,g):
        w.until(lambda s:s["modal"]=="upgrade" and s["allocators"]==[1,2],"two reward owners")
    record(h,g,"02-cross-seat-rewards")
    before = [w.state["layers"]["view_ids"] for w in (h,g)]
    for w in (h,g):
        n=len(w.state["upgrades"])
        assert n==4
        w.call("operator","白金")
        w.until(lambda s:len(s["upgrades"])==3,"one card assigned")
        w.call("button","全部分配给随机角色")
        w.until(lambda s:not s["upgrades"],"remaining rewards assigned")
        record(h,g,"03-host-done" if w is h else "04-both-done")
    assert before == [w.state["layers"]["view_ids"] for w in (h,g)]
    player = next(w for w in (h,g) if any(c[2]=="ready" for c in w.state["hand"]))
    card(player,next(c[1] for c in player.state["hand"] if c[2]=="ready"))
    record(h,g,"05-after-reward-play")
