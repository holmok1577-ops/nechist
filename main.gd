extends Node2D

const Battle = preload("res://battle.gd")
const Art = preload("res://sprites.gd")
const MENU = preload("res://assets/menu.png")
var b = Battle.new()
var page := "home"
var cursor := 0
var facing_left=false
const ZOOM = 1.3
var camera = Transform2D.IDENTITY
var projected = Rect2()
var expanded=false
const Profile=preload("res://profile.gd")
var profile=Profile.new("user://smoke.cfg" if "--smoke" in OS.get_cmdline_user_args() else "user://records.cfg")
var audio=preload("res://sound.gd").new()
var option=0
var reward=0
var yard_message=""
var sprites := []
const FIELD=preload("res://assets/field.png")
var ARENAS=[FIELD,FIELD,FIELD]
var LORDS=FIELD
var region=0
var completed_now=false
const GIFTS=preload("res://assets/gifts.png")
const MOBS=preload("res://assets/mobs.png")
var touch=false
var finger=-1
var stick=Vector2.ZERO
var anchor=Vector2(117,396)
var show_beasts=true
var map_left=false
const CAST=preload("res://assets/cast.png")
var HEROES=FIELD
const CARDS=preload("res://assets/cards.png")
var chosen=0
var moss
var font := ThemeDB.fallback_font
const GOLD = Color("ffcf58")
const IVORY = Color("ffeaca")

var web_pause

func pause_from_web(_args):
    if page=="battle" and b.state=="play":
        b.state="pause"
        reset_stick()
        publish_local_report()
        queue_redraw()

var waiting={}
var pending={}
var media_notice=""
const EXTRA=["marsh","bridge","bosses","heroes"]

func set_media(key,tex):
    match key:
        "marsh":ARENAS[1]=tex
        "bridge":ARENAS[2]=tex
        "bosses":LORDS=tex
        "heroes":HEROES=tex
    waiting.erase(key)
    if waiting.is_empty():media_notice=""
    queue_redraw()

func fetch_media(key):
    if pending.has(key):return
    pending[key]=true
    var req=HTTPRequest.new()
    add_child(req)
    req.timeout=60
    req.request_completed.connect(func(result,code,_headers,body):
        pending.erase(key)
        req.queue_free()
        var img=Image.new()
        if result==HTTPRequest.RESULT_SUCCESS and code==200 and img.load_png_from_buffer(body)==OK:
            set_media(key,ImageTexture.create_from_image(img))
        else:
            media_notice="Не удалось загрузить ресурсы. Нажми «В бой» ещё раз"
            queue_redraw())
    var url=JavaScriptBridge.get_interface("window").location.href.get_base_dir()
    if req.request(url+"/"+key+".png")!=OK:
        pending.erase(key)
        req.queue_free()

var circle_stamp:Texture2D
var diamond_stamp:Texture2D

func stamp(diamond):
    var im=Image.create(64,64,false,Image.FORMAT_RGBA8)
    im.fill(Color.TRANSPARENT)
    for y in 64:
        for x in 64:
            var d=(Vector2(x,y)-Vector2(31.5,31.5)).abs()
            if (d.x+d.y if diamond else d.length())<=32:im.set_pixel(x,y,Color.WHITE)
    return ImageTexture.create_from_image(im)

func disc(center,radius,color):
    var half=Vector2.ONE*radius
    draw_texture_rect(circle_stamp,Rect2(center-half,half*2),false,color)

var quality=0
var show_fps=false
var frames_seen=0
var elapsed_real=0.0
var slow_count=0
var video=ConfigFile.new()
var terrain=Node2D.new()
var radar=Node2D.new()
var map_at=-1.0
var map_expanded=false
var terrain_key=[]

func balance():
    if OS.has_feature("web"):
        var raw=JavaScriptBridge.get_interface("window").parent.nechistBalance
        if typeof(raw)==TYPE_STRING:
            var config=JSON.parse_string(raw)
            if config is Dictionary and config.has("values"):return config
    return {"revision":0,"values":{}}

var small_frame=false

func update_resolution():
    var small=page=="battle" and low_detail
    if small_frame==small or not OS.has_feature("web"):return
    small_frame=small
    var browser=JavaScriptBridge.get_interface("window")
    if browser.battleResolution!=null:browser.battleResolution(small)

var low_detail=false

func _process(delta):
    low_detail=quality==1
    update_resolution()
    if page!="battle" or b.state!="play":return
    frames_seen+=1
    elapsed_real+=delta
    if delta>0.05:slow_count+=1
func _ready():
    video.load("user://graphics.cfg")
    quality=1 if video.get_value("video","quality",0)==1 else 0
    show_fps=video.get_value("video","fps",false)
    add_child(terrain)
    terrain.z_index=-1
    terrain.draw.connect(draw_terrain)
    add_child(radar)
    radar.draw.connect(draw_radar)
    circle_stamp=stamp(false)
    diamond_stamp=stamp(true)
    if OS.has_feature("web"):
        Engine.physics_ticks_per_second=30
        get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    for key in EXTRA:
        if OS.has_feature("web"):
            waiting[key]=true
            fetch_media.call_deferred(key)
        else:set_media(key,load("res://assets/"+key+".png"))

    if OS.has_feature("web"):
        profile.bind_web()
        web_pause=JavaScriptBridge.create_callback(pause_from_web)
        var win=JavaScriptBridge.get_interface("window")
        win.nechistPause=web_pause
    get_tree().auto_accept_quit=false
    add_child(audio)
    audio.volume=profile.read("effects",3)
    audio.music=profile.read("music",2)
    if profile.read("fullscreen",false):get_window().mode=Window.MODE_FULLSCREEN
    for p in [Art.HERO,Art.TREE,Art.SHADOW,Art.BAT,Art.GIANT,Art.GIANT,Art.PINE,Art.HEART]:
        sprites.append(Art.make(p))
    var rng = RandomNumberGenerator.new()
    rng.seed = 17
    var im=Image.create(110,110,false,Image.FORMAT_RGBA8)
    im.fill(Color.TRANSPARENT)
    for y in 110:
        for x in 110:
            var d=Vector2(x-55,y-55).length()
            if d+rng.randf_range(-4,4)>48:continue
            var lum=0.78+0.12*sin(x*0.22+y*0.15)+rng.randf_range(-0.15,0.15)
            var c=Color("98b536")*lum
            c.a=clampf((53-d)*0.15,0,1)
            im.set_pixel(x,y,c)
            if y>3 and rng.randf()<0.08:
                im.fill_rect(Rect2i(x,y-3,1,3),Color("547029"))
                im.set_pixel(x,y-3,Color("c1d956"))
            if y>2 and rng.randf()<0.003:
                im.fill_rect(Rect2i(x,y-2,3,2),IVORY)
                im.set_pixel(x+1,y-1,GOLD)
    moss=ImageTexture.create_from_image(im)
    if OS.has_feature("web"):
        var host=JavaScriptBridge.get_interface("window").parent
        if host.startTutorial==true:
            host.startTutorial=false
            start_practice()
    if "--smoke" in OS.get_cmdline_user_args():
        smoke()

func hero_action():
    if profile.unlocked(chosen):
        page="lands"
    elif profile.purchase(chosen):
        audio.play("gift")

func train():
    if profile.unlocked(chosen):
        option=0
        yard_message=""
        page="training"
        discard_changes()

var lesson=0
func finish_lesson():
    lesson=0
    profile.cfg.set_value("yard","tutorial",true)
    profile.save()

func update_lesson():
    if lesson==0:return
    if lesson==1 and b.travel>=45:lesson=2
    if lesson==2 and (b.energy>=5 or b.first_base>=0):lesson=3
    if lesson==3 and b.first_base>=0:lesson=4
    if lesson==4 and b.casts.max()>0:
        lesson=5

func draw_lesson():
    var task=[
        "Веди пальцем слева, чтобы идти" if touch else "Сделай несколько шагов • WASD или стрелки",
        "Подойди к врагам • автоатака соберёт энергию %d/5"%mini(5,b.energy),
        "Нажми «Строить» на свободном участке" if touch else "Нажми E на свободном участке",
        "Собери энергию для навыка" if b.energy<b.cost else ("Рядом с врагом нажми на умение справа" if touch else "Рядом с врагом нажми пробел для магии"),
        "Займи 8 участков • по 5 энергии за базу"
    ]
    box(207,112,546,42)
    label("%d/6   %s"%[lesson,task[lesson-1]],434,133,14,IVORY)
    label("Пропустить",693,133,13,GOLD)

func start_practice():
    last_menu_item=5
    chosen=0
    region=0
    start(true)

func accessible(index):
    for prior in index:
        if not cleared(prior):return false
    return true

func start(practice=false):
    if not practice and not accessible(region):return
    var needed=[]
    if region>0:needed.append_array([EXTRA[region-1],"bosses"])
    if chosen>0:needed.append("heroes")
    for key in needed:
        if waiting.has(key):
            media_notice="Загрузка ресурсов… Подожди и нажми «В бой»"
            for item in waiting:fetch_media(item)
            return
    media_notice=""
    if not profile.unlocked(chosen):
        page="heroes"
        return
    expanded=false
    reset_stick()
    map_left=false
    b = Battle.new(chosen,region,practice)
    terrain_key=[]
    map_at=-1.0
    frames_seen=0
    elapsed_real=0.0
    slow_count=0
    completed_now=false
    if not practice:
        var config=balance()
        b.tuning=config.values
        b.balance_id=int(config.revision)
        profile.apply(b)
        b.start_home()
    reward=0
    b.rng.randomize()
    lesson=1 if practice else 0
    page = "battle"
    cursor = 0
    publish_local_report()

func test_report():
    var result={"pause":"Пауза","win":"Победа","loss":"Поражение","play":"В бою","gift":"Выбор дара"}
    return "%s • %s • %s • %d с\nЗемли %d/%d, максимум %d, потери %d, улучшений баз %d\nПервая база %s, босс %s, убийств %d, воевод %d\nНавыки 1/2/3 %s, даров %d, здоровье %d/%d, награда %d\nПоследний урон — %s"%[
        Battle.NAMES[b.hero],Battle.LANDS[b.region],result[b.state],int(b.time),
        b.owned.size(),b.COUNT,maxi(b.peak,b.owned.size()),b.captures_lost,b.upgrades,
        "%d с"%b.first_base if b.first_base>=0 else "—","%d с"%b.first_boss if b.first_boss>=0 else "—",b.kills,b.slain,
        str(b.casts),b.inventory.size(),b.hp,b.max_hp,reward,b.last_hit if b.last_hit else "нет"]

func publish_local_report():
    if OS.has_feature("web"):
        var win=JavaScriptBridge.get_interface("window")
        win.parent.postMessage("nechist-report|"+test_report(),win.location.origin)

func _notification(what):
    if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():shutdown()
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT and page=="battle" and b.state=="play":
        b.state="pause"
        publish_local_report()
        reset_stick()
        queue_redraw()

func _physics_process(dt):
    audio.battle=page=="battle" and b.state=="play"
    if page!="battle" or b.state!="play": return
    var v = Vector2(axis(KEY_D,KEY_RIGHT)-axis(KEY_A,KEY_LEFT),axis(KEY_S,KEY_DOWN)-axis(KEY_W,KEY_UP))+stick
    if v.x!=0:facing_left=v.x<0
    var previous=[b.hp,b.kills,b.shot,b.warnings]
    var tick=int(b.time/5)
    b.step(dt,v)
    update_lesson()
    if b.state=="play" and int(b.time/5)!=tick:publish_local_report()
    if b.warnings>previous[3]:audio.play("boss")
    if b.hp<previous[0]:audio.play("hit")
    elif b.kills>previous[1]:audio.play("spark")
    elif b.shot>previous[2] and not b.bolts.is_empty():audio.play("shot")
    if b.state=="gift":
        reset_stick()
        cursor=0
        audio.play("gift")
    if b.state in ["loss","win"]:
        reset_stick()
        if b.practice:
            if b.state=="win":finish_lesson()
            audio.play(b.state)
            queue_redraw()
            return
        var old_count=wins()
        reward=profile.finish(b,Battle.IDS[region])
        if OS.has_feature("web"):
            var parent=JavaScriptBridge.get_interface("window").parent
            if parent.recordRun!=null:
                var levels=profile.development(b.hero)
                parent.recordRun(JSON.stringify({"revision":b.balance_id,"build":0 if levels==0 else 1 if levels<16 else 2 if levels<48 else 3,"guards":b.slain,"trees":b.builds,"gifts":b.gifts,"fps":roundi(frames_seen/maxf(0.01,elapsed_real)),"slow":roundi(100.0*slow_count/maxi(1,frames_seen)),"hero":b.hero,"land":b.region,"result":b.state,"seconds":int(b.time),"kills":b.kills,"peak":maxi(b.peak,b.owned.size()),"losses":b.captures_lost,"base":b.first_base,"boss":b.first_boss,"casts":b.casts,"leaves":reward}))
        completed_now=old_count<3 and wins()==3
        publish_local_report()
        audio.play(b.state)
    queue_redraw()

func axis(a,k):
    return int(Input.is_physical_key_pressed(a) or Input.is_key_pressed(k))

func reset_stick():
    finger=-1
    stick=Vector2.ZERO
    anchor=Vector2(117,396)

func press(k):
    var key=InputEventKey.new()
    key.physical_keycode=k
    key.pressed=true
    _input(key)

func gift_rect(i):
    return Rect2(111+i*244,142,230,217)

func tap_battle(pos):
    if lesson and b.state=="play" and (Rect2(550,105,105,40) if b.engaged else Rect2(634,112,119,42)).has_point(pos):
        home()
        return
    if b.state=="gift":
        for i in 3:
            if gift_rect(i).has_point(pos):
                cursor=i
                b.choose(i)
                audio.play("gift")
        return
    if b.state!="play":
        if not Rect2(108,346,744,68).has_point(pos):return
        if b.state=="pause":press(KEY_ESCAPE if pos.x<480 else KEY_M)
        else:press(KEY_ENTER if pos.x<480 else KEY_ESCAPE)
        return
    for i in 3:
        if Rect2(325+104*i,435,102,48).has_point(pos):
            press(KEY_1+i)
            return
    if Rect2(644,483,304,57).has_point(pos):
        press(KEY_R)
    elif Rect2(649,0,90,61).has_point(pos):
        press(KEY_ESCAPE)
    elif expanded or Rect2(12 if map_left else 778,54,172,118).has_point(pos):
        press(KEY_TAB)
    elif (touch and pos.distance_to(Vector2(870,389))<=57) or Rect2(328,481,304,59).has_point(pos):
        press(KEY_SPACE)
    elif (touch and pos.distance_to(Vector2(753,428))<=47) or Rect2(12,481,304,59).has_point(pos):
        press(KEY_E)

var draft=null
var confirm_upgrade=false
var changed=false
const SAVE_RECT=Rect2(491,435,315,45)
const UNDO_RECT=Rect2(300,435,178,45)
const BACK_RECT=Rect2(143,435,145,45)
const YES_RECT=Rect2(491,309,178,50)
const NO_RECT=Rect2(291,309,178,50)

func discard_changes():
    draft=Profile.new()
    draft.preview=true
    draft.price_percent=int(balance().values.get("prices",100))
    draft.cfg.clear()
    draft.cfg.parse(profile.cfg.encode_to_text())
    changed=false
    confirm_upgrade=false
    yard_message=""

func save_changes():
    if not changed or confirm_upgrade:return
    var prior=profile.cfg.encode_to_text()
    var section="hero_"+str(chosen) if page=="training" else "yard"
    for i in (9 if page=="training" else 6):
        var field=("skill_" if page=="training" else "level_")+str(i)
        if draft.cfg.has_section_key(section,field):
            profile.cfg.set_value(section,field,draft.cfg.get_value(section,field))
    profile.cfg.set_value("yard","leaves",draft.read("leaves"))
    if not profile.save():
        profile.cfg.clear()
        profile.cfg.parse(prior)
        yard_message="Не удалось сохранить"
        return
    discard_changes()
    yard_message="Изменения применены"
    audio.play("plant")

func ask_upgrade():
    var hero=page=="training"
    var lvl=draft.talent(chosen,option) if hero else draft.level(option)
    var cost=draft.tuition(chosen,option) if hero else draft.price(option)
    if lvl>=(Profile.HERO_CAP if hero else Profile.CAP):yard_message="Высший уровень"
    elif draft.read("leaves")<cost:yard_message="Не хватает листьев"
    else:confirm_upgrade=true

func accept_upgrade():
    if not confirm_upgrade:return
    confirm_upgrade=false
    var ok=draft.purchase(chosen,option) if page=="training" else draft.buy(option)
    if ok:
        changed=true
        yard_message=""

func close_panel():
    if changed:
        yard_message="Сначала сохраните или отмените изменения"
    elif page=="training":page="heroes"
    else:home()

func draw_confirmation():
    var hero=page=="training"
    var stats=Battle.new(chosen if hero else 0)
    draft.apply(stats)
    var fields=["Стрелы","Защита","Здоровье",Battle.SPELLS[chosen],"Молния","Буря","Пробивание","Темп атаки","Скорость"] if hero else Profile.NAMES
    var metrics=["Сила стрел","Защита, %","Здоровье","Урон","Урон","Урон","Пробивание, %","Темп атаки, %","Скорость, %"] if hero else ["Здоровье","Прочность древня I","Начальная энергия","Сила стрел","Лечение тройки III, ОЗ/с","Защита, %"]
    var values=[stats.power,stats.resistance,stats.max_hp,stats.spell_damage(0),stats.spell_damage(1),stats.spell_damage(2),stats.pierce,100+stats.fire_speed,100*stats.stride] if hero else [stats.max_hp,stats.max_building_hp,stats.energy,stats.power,stats.healing,stats.resistance]
    var delta=[1.5,2,5,1,1,1,5,5,2.5] if hero else Profile.YARD_STEP
    var cost=draft.tuition(chosen,option) if hero else draft.price(option)
    var value=values[option]
    draw_rect(Rect2(0,0,960,540),Color("090611db"))
    box(191,123,578,269,true)
    label("Улучшить • "+fields[option]+"?",480,162,26,GOLD)
    label(metrics[option]+"    %s  →  %s"%[str(snappedf(value,0.01)),str(snappedf(value+delta[option],0.01))],480,207,24)
    label("Цена %d   •   Листья %d → %d"%[cost,draft.read("leaves"),draft.read("leaves")-cost],480,247,17,GOLD)
    label("Спишем после сохранения" if hero else "Для всех героев • пример на Лешем",480,277,16)
    box(291,309,178,50)
    box(491,309,178,50,true)
    label("Нет   Esc",380,334,18)
    label("Да   Enter",580,334,18,GOLD)

func edit_input(e):
    var count=9 if page=="training" else 6
    var pitch=30 if count==9 else 44
    if draft==null:discard_changes()
    if e is InputEventKey and e.pressed and not e.echo:
        var k=e.physical_keycode
        if confirm_upgrade:
            if k==KEY_ENTER:accept_upgrade()
            elif k==KEY_ESCAPE:confirm_upgrade=false
            return
        if k==KEY_ESCAPE:close_panel()
        elif k==KEY_ENTER:ask_upgrade()
        elif k==KEY_S and e.ctrl_pressed:save_changes()
        elif k==KEY_Z and e.ctrl_pressed and changed:discard_changes()
        elif k in [KEY_W,KEY_UP]:option=(option+count-1)%count
        elif k in [KEY_S,KEY_DOWN]:option=(option+1)%count
    elif (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed) or (e is InputEventScreenTouch and e.pressed and not e.canceled):
        var pos=e.position
        if confirm_upgrade:
            if YES_RECT.has_point(pos):accept_upgrade()
            elif NO_RECT.has_point(pos):confirm_upgrade=false
            return
        if BACK_RECT.has_point(pos):close_panel()
        elif SAVE_RECT.has_point(pos):save_changes()
        elif UNDO_RECT.has_point(pos) and changed:discard_changes()
        else:
            for i in count:
                if Rect2(150,125+i*pitch,660,pitch-2).has_point(pos):
                    option=i
                    ask_upgrade()
                    break

func _input(e):
    if page in ["yard","training"]:
        edit_input(e)
        queue_redraw()
        return
    queue_redraw()
    if e is InputEventScreenDrag:
        if e.index==finger:stick=((e.position-anchor)/49).limit_length()
        return
    if e is InputEventScreenTouch:
        touch=true
        if not e.pressed or e.canceled:
            if e.index==finger:reset_stick()
            return
        if page=="battle":
            if b.state=="play" and not expanded and e.position.x<480 and e.position.y>176 and e.position.y<480 and not Rect2(325,435,312,48).has_point(e.position):
                if finger<0:
                    finger=e.index
                    anchor=e.position
                return
            tap_battle(e.position)
        else:
            var tap=InputEventMouseButton.new()
            tap.button_index=MOUSE_BUTTON_LEFT
            tap.position=e.position
            tap.pressed=true
            _input(tap)
        return
    if page=="battle" and b.state=="gift" and e is InputEventMouseMotion:
        for i in 3:
            if gift_rect(i).has_point(e.position):cursor=i
        return
    if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
        if page=="battle":
            tap_battle(e.position)
            return
        if page in ["settings","yard","info","training"]:
            if e.position.y>=435:
                if page=="training":page="heroes"
                else:home()
                return
            if page=="info":
                show_beasts=not show_beasts
                return
            for i in (6 if page in ["yard","training"] else 5):
                var hit=Rect2(150,125+i*44,660,42) if page in ["yard","training"] else Rect2(156,124+i*60,648,52)
                if hit.has_point(e.position):
                    option=i
                    var input=InputEventKey.new()
                    input.physical_keycode=KEY_LEFT if page=="settings" and e.position.x<648 else KEY_ENTER
                    input.pressed=true
                    _input(input)
            return
    if page=="heroes" and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
        for i in 4:
            if Rect2(44+i*220,90,212,274).has_point(e.position):chosen=i
        if Rect2(342,450,276,56).has_point(e.position):hero_action()
        elif Rect2(662,450,252,56).has_point(e.position):train()
        if Rect2(10,450,210,56).has_point(e.position):home()
        return
    if page=="lands" and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
        for i in 3:
            if Rect2(35+i*301,100,288,236).has_point(e.position):region=i
        if Rect2(342,450,276,56).has_point(e.position):start()
        if Rect2(10,450,210,56).has_point(e.position):page="heroes"
        return
    if page=="home" and (e is InputEventMouseMotion or (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT)):
        for i in MENU_ITEMS.size():
            if Rect2(106,MENU_TOP+i*MENU_STEP,236,MENU_STEP).has_point(e.position):
                cursor=i
                if e is InputEventMouseButton:menu_go()
                return
    if not e is InputEventKey or not e.pressed or e.echo:return
    var k=e.physical_keycode
    if page!="battle" or b.state!="play":audio.play("click")
    if k==KEY_F11:fullscreen()
    elif page=="home":
        if k in [KEY_W,KEY_UP]:cursor=(cursor+5)%6
        if k in [KEY_S,KEY_DOWN]:cursor=(cursor+1)%6
        if k==KEY_ENTER:menu_go()
        if k==KEY_ESCAPE:shutdown()
    elif page=="heroes":
        if k in [KEY_LEFT,KEY_A]:chosen=(chosen+3)%4
        if k in [KEY_RIGHT,KEY_D]:chosen=(chosen+1)%4
        if k==KEY_ESCAPE:home()
        if k==KEY_ENTER:hero_action()
        if k==KEY_R:train()
    elif page=="lands":
        if k in [KEY_LEFT,KEY_A]:region=(region+2)%3
        if k in [KEY_RIGHT,KEY_D]:region=(region+1)%3
        if k==KEY_ESCAPE:page="heroes"
        if k==KEY_ENTER:start()
    elif page=="settings":
        if k==KEY_ESCAPE:home()
        elif k in [KEY_W,KEY_UP]:option=(option+4)%5
        elif k in [KEY_S,KEY_DOWN]:option=(option+1)%5
        elif k in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D,KEY_ENTER]:
            change_setting(-1 if k in [KEY_LEFT,KEY_A] else 1)
    elif page!="battle":
        if page=="info" and k in [KEY_LEFT,KEY_RIGHT]:show_beasts=not show_beasts
        if k in [KEY_ESCAPE,KEY_ENTER]:page="home"
    elif b.state=="play":
        if k==KEY_TAB:
            expanded=not expanded
            reset_stick()
        var before=b.energy
        var final=b.boss
        if k==KEY_E:b.plant()
        if k==KEY_R:b.upgrade()
        if k in [KEY_1,KEY_2,KEY_3]:b.select_skill(k-KEY_1)
        if k==KEY_Q:
            var count=1+int(b.peak>=5)+int(b.peak>=12)
            b.select_skill((b.skill+1)%count)
        if k==KEY_SPACE:b.roots()
        if b.boss and not final:audio.play("boss")
        elif before>b.energy:audio.play("spell" if k==KEY_SPACE else "plant")
        if k==KEY_ESCAPE:
            b.state="pause"
            publish_local_report()
            reset_stick()
    elif b.state=="gift":
        if k in [KEY_A,KEY_LEFT]:cursor=(cursor+2)%3
        if k in [KEY_D,KEY_RIGHT]:cursor=(cursor+1)%3
        if k==KEY_ENTER:b.choose(cursor)
    elif b.state=="pause":
        if k in [KEY_ENTER,KEY_ESCAPE]:b.state="play"
        if k==KEY_M:home()
    elif k==KEY_ENTER:
        if b.practice:
            if b.state=="win":home()
            else:start_practice()
            return
        if b.state=="win":
            for i in 3:
                var next=(region+i+1)%3
                if accessible(next) and not cleared(next):
                    region=next
                    break
            page="heroes"
        else:start()
    elif k==KEY_ESCAPE:home()

var last_menu_item=0

func home():
    cursor=last_menu_item
    page="home"

func menu_go():
    last_menu_item=cursor
    if cursor==5:
        start_practice()
        return
    option=0
    yard_message=""
    page=["heroes","heroes","yard","info","settings"][cursor]
    if page=="yard":discard_changes()

func fullscreen():
    var enabled=get_window().mode!=Window.MODE_FULLSCREEN
    get_window().mode=Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
    profile.cfg.set_value("yard","fullscreen",enabled)
    profile.save()

func change_setting(delta):
    if option>=3:
        if option==3:quality=1-quality
        else:show_fps=not show_fps
        video.set_value("video","quality",quality)
        video.set_value("video","fps",show_fps)
        video.save("user://graphics.cfg")
        return
    if option==2:
        fullscreen()
        return
    if option==0:
        audio.volume=clampi(audio.volume+delta,0,5)
        profile.cfg.set_value("yard","effects",audio.volume)
        audio.play("plant")
    else:
        audio.music=clampi(audio.music+delta,0,5)
        profile.cfg.set_value("yard","music",audio.music)
    profile.save()

func draw_panel():
    if draft==null:discard_changes()
    var personal=page=="training"
    var yard=page!="settings"
    draw_texture_rect(MENU,Rect2(0,0,960,540),false,Color("604f5c"))
    box(100,45,760,450)
    var title=Battle.NAMES[chosen] if personal else "Подворье"
    label(title+"    •    Листья  %d"%draft.read("leaves") if yard else "Настройки",480,86,27,GOLD)
    if yard:label("Личное развитие" if personal else "Суммарные бонусы для всех героев",480,111,14,IVORY)
    for i in (9 if personal else 6 if yard else 5):
        var y=139+30*i if personal else 146+44*i if yard else 150+60*i
        if yard:box(150,y-(14 if personal else 21),660,28 if personal else 42,option==i)
        else:box(156,y-26,648,52,option==i)
        if personal:
            var names=["Стрелы","Защита","Здоровье",Battle.SPELLS[chosen],"Молния","Буря","Пробивание","Темп атаки","Скорость"]
            var level=draft.talent(chosen,i)
            label(names[i]+"    %d/8"%level,251,y,17,GOLD)
            label(Profile.BENEFITS[i],502,y,15)
            label("%d лист."%draft.tuition(chosen,i) if level<Profile.HERO_CAP else "Готово",727,y,17)
        elif yard:
            label(Profile.NAMES[i]+"    "+str(draft.level(i))+"/"+str(Profile.CAP),251,y,17,GOLD)
            label(draft.yard_text(i),502,y,15)
            label("%d лист."%draft.price(i) if draft.level(i)<Profile.CAP else "Максимум",727,y,16)
        else:
            label(["Эффекты","Музыка","Полный экран","Графика","Показывать FPS"][i],335,y,20)
            var value=["%d / 5"%audio.volume,"%d / 5"%audio.music,"Да" if get_window().mode==Window.MODE_FULLSCREEN else "Нет",["Полная","Экономная"][quality],"Да" if show_fps else "Нет"][i]
            label("‹   "+value+"   ›",648,y,20,GOLD)
    if changed:
        label(yard_message if yard_message else "Выбрано на %d лист. • ещё не сохранено"%(profile.read("leaves")-draft.read("leaves")),480,411,17,GOLD)
    elif personal:
        var stats=Battle.new(chosen)
        draft.apply(stats)
        label(yard_message if yard_message else "Показатели с учётом подворья",480,400,15,GOLD)
        label("Здоровье %d   •   Стрелы %s   •   Защита %s%%   •   Навыки %d / %d / %d"%[stats.hp,stats.power,stats.resistance,stats.spell_damage(0),stats.spell_damage(1),stats.spell_damage(2)],480,424,16)
    elif yard:
        label(yard_message if yard_message else "Лист за 3 участка и за воеводу • +4 за победу",480,399,17)
        label("Рекорд в бору    •    %d теней"%draft.cfg.get_value("forest","best",0),480,424,15)
    if profile.error!=OK:label("Ошибка сохранения прогресса",480,122,16,Color.SALMON)
    if yard:
        for r in [BACK_RECT,UNDO_RECT,SAVE_RECT]:box(r.position.x,r.position.y,r.size.x,r.size.y,changed and r==SAVE_RECT)
        label("Назад",215,457,16)
        label("Отменить",389,457,16,IVORY if changed else Color.DIM_GRAY)
        label("Сохранить изменения",649,457,17,GOLD if changed else Color.DIM_GRAY)
        if confirm_upgrade:draw_confirmation()
    else:label("← →   Изменить       Esc   Назад",480,458,17,GOLD)

func cleared(index):
    return profile.cfg.get_value(Battle.IDS[index],"wins",0)>0

func wins():
    return int(cleared(0))+int(cleared(1))+int(cleared(2))

func draw_lands():
    draw_texture_rect(ARENAS[region],Rect2(0,0,960,540),false,Color("42364c"))
    box(250,18,460,58)
    label("Земли под защитой    %d / 3"%wins(),480,47,25,GOLD)
    for i in 3:
        var x=35+i*301
        box(x,100,288,236,region==i)
        draw_texture_rect(ARENAS[i],Rect2(x+7,107,274,150),false)
        var tex=CAST if i==0 or waiting.has("bosses") else LORDS
        var area=Rect2(627,671,608,521) if i==0 or waiting.has("bosses") else lord_region(i)
        draw_texture_rect_region(tex,Rect2(x+61,115,166,138),area)
        label(Battle.LANDS[i],x+144,280,21,GOLD if region==i else IVORY)
        label("Закрыто" if not accessible(i) else ("Защищено" if cleared(i) else Battle.LORDS[i]),x+144,312,16,Color.GREEN_YELLOW if cleared(i) else IVORY)
    label("%d × %d    •    "%[Battle.GRIDS[region].x,Battle.GRIDS[region].y]+Battle.RULES[region],480,370,19)
    if not accessible(region):label("Сначала пройди «"+Battle.LANDS[0 if not cleared(0) else 1]+"»",480,410,18,GOLD)
    elif media_notice:label(media_notice,480,410,16,GOLD)
    else:label("Рекорд   %d    •    Побед   %d"%[profile.cfg.get_value(Battle.IDS[region],"best",0),profile.cfg.get_value(Battle.IDS[region],"wins",0)],480,410,17,GOLD)
    box(342,450,276,56,accessible(region))
    label("Enter   В бой" if accessible(region) else "Закрыто",480,478,22,GOLD)
    label("Esc   Назад",120,478)
    label("←   Выбор   →",821,478)

func lord_region(index):
    var size=LORDS.get_size()
    return Rect2(0,0,size.x*0.49,size.y) if index==1 else Rect2(size.x*0.5,0,size.x*0.5,size.y)

func draw_heroes():
    draw_texture_rect(FIELD,Rect2(0,0,960,540),false,Color("51485f"))
    box(309,18,342,58)
    label("Выбор героя",480,46,30,GOLD)
    box(707,25,205,42)
    label("Листья   %d"%profile.read("leaves"),809,46,19,GOLD)
    for i in 4:
        var x=44+i*220
        var c=Color.WHITE if chosen==i else Color("aba6b3")
        box(x,90,212,274,chosen==i)
        draw_texture_rect_region(CARDS,Rect2(x+9,99,194,211),Rect2([61,465,861,1259][i],180,350,393),c)
        if not profile.unlocked(i):
            draw_rect(Rect2(x+9,99,194,211),Color("130f21a8"))
            box(x+15,263,182,39)
            label("Демо" if profile.demo else "%d листьев"%Profile.COSTS[i],x+106,282,17,GOLD)
        label(Battle.NAMES[i],x+106,335,21,GOLD if chosen==i else IVORY)
    label(Battle.BUILDINGS[chosen]+"    •    "+Battle.SPELLS[chosen],480,389,21,Battle.COLORS[chosen])
    label(Battle.DETAILS[chosen],480,412,17)
    label("Молния и Буря   •   "+["связывают корнями","сковывают даже босса","дают краткий щит","наносят ещё 2 урона"][chosen],480,433,15,Color.AQUA)
    box(342,450,276,56,true)
    if profile.unlocked(chosen):
        label("Enter    К карте",480,478,22,GOLD)
        box(662,450,252,56)
        label("R    Развитие",788,478,21,GOLD)
    else:
        var price=Profile.COSTS[chosen]
        label("Открыть бесплатно (демо)" if profile.demo else "Купить за %d лист."%price,480,478,17 if profile.demo else 20,GOLD)
        if not profile.demo and profile.read("leaves")<price:label("Нужно ещё %d"%[price-profile.read("leaves")],788,478,18,Color.SALMON)
    label("Esc   Назад",120,478)
    if profile.error!=OK:label("Ошибка сохранения",154,46,16,Color.SALMON)

func draw_book():
    draw_texture_rect(MENU,Rect2(0,0,960,540),false,Color("554151"))
    box(52,22,856,496)
    label("Бестиарий",480,61,31,GOLD)
    if show_beasts:
        for i in 5:
            var x=166+i*157
            var tex=CAST if i==0 else MOBS
            var area=Rect2(135,776,359,357) if i==0 else mob_area(i-1)
            draw_texture_rect_region(tex,Rect2(x-67,105,134,134),area)
            label(["Тень","Нетопырь","Громила","Щитоносец","Волк"][i],x,258,19,GOLD)
            label(["Преследует","Летит быстро","Много сил","Гасит стрелы","Рывок"][i],x,288,15)
            label("Урон %d   •   +%d эн."%[[10,8,24,16,18][i],[2,2,4,3,3][i]],x,315,14,Color.AQUA)
        label("Стрелки и маги бьют издали. Против них нужны древни II уровня.",480,365,18)
        label("Золото — воевода. Оранжевый — осада. Её достают герой и древни III уровня.",480,400,17)
        label("Воевода даёт дар и усиливает войска на 1%. Каждая волна усиливает босса на 0,2%.",480,430,15,GOLD)
        label("←  Боссы  →       •       Esc   Назад",480,466,20,GOLD)
        return
    for i in 3:
        var x=212+i*268
        var tex=CAST if i==0 or waiting.has("bosses") else LORDS
        var area=Rect2(627,671,608,521) if i==0 or waiting.has("bosses") else lord_region(i)
        draw_texture_rect_region(tex,Rect2(x-90,92,180,151),area)
        label(Battle.LORDS[i],x,264,21,GOLD)
        label(["Чередует залп и рывок.","Плюётся ядом и прыгает.","Бьёт по трём направлениям."][i],x,296,16)
        label(["Уходи с линии рывка.","Выходи из водоворота.","Пройди между шарами."][i],x,320,16)
        label("%d ОЗ • "%Battle.HEALTH[i]+Battle.RITES[i],x,345,16,GOLD)
    label("Боссы получают половину урона от построек. Выходи из опасных кругов.",480,377,17)
    label("Займи всё вокруг логова. Умения разбивают три печати.",480,407,18)
    label("←  Противники  →       •       Esc   Назад",480,466,20,GOLD)

func mob_area(idx):
    var size=MOBS.get_size()*0.5
    return Rect2(Vector2(idx%2,floori(idx/2.0))*size,size)

func box(x,y,w,h,lit=false):
    var rect=Rect2(x,y,w,h)
    draw_rect(rect,Color("1a1119"))
    draw_rect(rect.grow(-2),GOLD if lit else Color("a96b40"),false,3 if lit else 2)
    if w<130 or (page=="battle" and low_detail):return
    for side in [x+10,x+w-10]:
        for r in [7,4]:
            var p=Vector2(side+sign(side-x-w*0.5)*-4,y+h*0.5)
            draw_polyline(PackedVector2Array([p+Vector2.LEFT*r,p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r]),Color("ed4121"),2)

func label(text,x,y,size=18,col=IVORY):
    draw_string(font,Vector2(x-480,y+size*0.34),text,HORIZONTAL_ALIGNMENT_CENTER,960,size,col)

const RUNNERS=preload("res://assets/runners.png")
const HUNTERS=preload("res://assets/hunters.png")
const KINGS=preload("res://assets/kings.png")
# Hand-set gutters and ground lines for each four-frame strip.
const STRIPS=[
    [0,313,620,944,1254,0,312],
    [0,313,620,944,1254,313,618],
    [0,313,620,944,1254,619,928],
    [0,313,620,944,1254,929,1240],
    [0,313,640,956,1254,0,311],
    [0,318,632,961,1254,313,603],
    [0,319,626,949,1254,615,930],
    [0,319,619,943,1254,960,1206],
    [0,320,619,950,1254,30,279],
    [0,339,625,958,1254,320,606],
    [0,338,622,966,1254,617,903],
    [0,321,620,949,1254,916,1210]
]

func sprite(i,pos,scale_px,tint=Color.WHITE,enemy=null):
    if i in [0,1,2,3,4,5,8,9]:
        var area=[Rect2(67,65,523,490),Rect2(667,65,523,490),Rect2(135,776,359,357),Rect2(),Rect2(),Rect2(627,671,608,521),Rect2(),Rect2(),Rect2(),Rect2()][i]
        var w=[103,90,52,57,84,150,0,0,72,85][i]
        var tex=CAST
        if i in [3,4,8,9]:
            tex=MOBS
            area=mob_area([3,4,8,9].find(i))
        if i==5 and region>0:
            tex=LORDS
            area=lord_region(region)
            w=180 if region==1 else 205
        if i<2 and chosen>0:
            tex=HEROES
            area=Rect2((chosen-1)*512,i*512,512,512)
            w=106 if i==0 else 87
        if i==1:w+=10*(scale_px-4)
        var h=roundf(w*area.size.y/area.size.x)
        var flip=(i==0 and facing_left) or (i>=2 and pos.x<b.player.x)
        if i==0 and chosen==3:flip=not flip
        draw_set_transform_matrix(camera*Transform2D(0,Vector2(1,0.25),0,Vector2(pos.x,pos.y-4).round()))
        if not low_detail:disc(Vector2.ZERO,w*0.37,Color(0,0,0,0.38))
        var beat=sin(b.time*(14 if i==0 and b.walking else 5)+i)
        var tilt=0.0
        var lift=0.0
        if i==0:
            if b.walking:
                lift=absf(beat)*5
                tilt=beat*0.055
            tilt+=(1 if flip else -1)*sin(b.cast_flash*PI/0.48)*0.19
        elif i!=1:
            tilt=beat*0.045
            lift=absf(beat)*(7 if i==3 else 3)
        var row=-1
        var phase=0.0
        if i==0 and b.walking:
            row=chosen
            phase=b.travel/15.0
            flip=facing_left
            tilt*=0.45
            lift=3*maxf(0,cos(phase*PI))
        elif enemy!=null and (enemy.travel>0 or i==3) and enemy.aim<=0 and enemy.rush<=0.32:
            row=[8,4,5,9+region,6,7][enemy.kind]
            phase=enemy.travel/[9.0,8.0,10.0,19.0,10.0,8.0][enemy.kind]
            if i==3 and enemy.bound<=0:phase=b.time*13.0
            if row==10:lift=16*maxf(0,-cos(phase*PI))
            flip=enemy.left
        if row>=0:
            var frame=int(phase)%4
            var strip=STRIPS[row]
            tex=RUNNERS if row<4 else HUNTERS if row<8 else KINGS
            area=Rect2(strip[frame],strip[5],strip[frame+1]-strip[frame],strip[6]-strip[5])
            h=[96,98,87,99,56,75,65,59,50,125,132,159][row]
            w=roundf(h*area.size.x/area.size.y)
        if enemy!=null and enemy.elite:
            h*=1.35
            w*=1.35
            tint*=Color(1.6,1.1,0.7)
        draw_set_transform_matrix(camera*Transform2D(tilt,Vector2(-1 if flip else 1,1+beat*0.018),0,(pos-Vector2(0,lift)).round()))
        draw_texture_rect_region(tex,Rect2(-w*0.5,-h,w,h),area,tint*Color(1.32,1.22,1.12) if i==4 else tint)
        draw_set_transform_matrix(camera)
        return
    var size=sprites[i].get_size()*scale_px
    draw_texture_rect(sprites[i],Rect2((pos-size*Vector2(0.5,1)).round(),size),false,tint)

const MENU_FACE = preload("res://assets/menu-bold.ttf")

const MENU_ITEMS = ["В поход","Герои","Подворье","Бестиарий","Настройки","Обучение"]
const MENU_TOP = 231
const MENU_STEP = 47

func draw_home_controls():
    # Sample the illuminated and idle carvings separately from their lettering.
    for i in MENU_ITEMS.size():
        var active = i == cursor
        var top = MENU_TOP + MENU_STEP*i
        var frame = Rect2(185,403,410,82) if active else Rect2(196,490,388,80)
        draw_texture_rect_region(MENU,Rect2(106,top,236,47),frame)
        for strip in 6:
            draw_texture_rect_region(MENU,Rect2(164+20*strip,top+8,20,31),Rect2(269,505,33,49))
        for offset in [2,0]:
            var ink = Color("ffda48") if active else Color("ffe3a0")
            draw_string(MENU_FACE,Vector2(106,top+31+offset),MENU_ITEMS[i],HORIZONTAL_ALIGNMENT_CENTER,236,24,Color("100909") if offset else ink)
    var y=MENU_TOP+24+MENU_STEP*cursor
    for row in range(-4,5):
        var width=3*(5-abs(row))
        draw_rect(Rect2(89,y+row*3-2,width+4,6),Color("35151a"))
    for row in range(-4,5):
        draw_rect(Rect2(91,y+row*3,3*(5-abs(row)),3),GOLD)

var last_web_mode=""

func _draw():
    terrain.visible=page=="battle"
    radar.visible=page=="battle" and b.state=="play"
    if OS.has_feature("web"):
        var mode="battle" if page=="battle" and b.state in ["play","pause","gift"] else ("draft" if changed or confirm_upgrade else "menu")
        if mode!=last_web_mode:
            last_web_mode=mode
            var host=JavaScriptBridge.get_interface("window").parent
            if host.nechistMode!=null:host.nechistMode(mode)
    if page=="lands":
        draw_lands()
        return
    if page in ["yard","settings","training"]:
        draw_panel()
        return
    if page=="heroes":
        draw_heroes()
        return
    if page!="battle":
        draw_texture_rect(MENU,Rect2(0,0,960,540),false)
        if page=="home":
            draw_home_controls()
        else:
            draw_book()
        return
    var accent=Battle.COLORS[chosen]
    var visible_size=Vector2(960,540)/ZOOM
    projected=Rect2((b.player-visible_size/2).clamp(Vector2.ZERO,b.WORLD-visible_size),visible_size)
    camera=Transform2D(0,Vector2.ONE*ZOOM,0,(-projected.position*ZOOM).round())
    draw_set_transform_matrix(camera)
    terrain.transform=camera
    var key=[b.revision,b.owned.size(),b.boss,low_detail,region,chosen]
    if key!=terrain_key:
        terrain_key=key
        terrain.queue_redraw()
    var visible_trees=projected.grow(120)
    for t in b.trees:
        if low_detail:break
        if not visible_trees.has_point(t.pos):continue
        draw_texture_rect(moss,Rect2(t.pos-Vector2(110,110),Vector2(220,220)),false,Color.WHITE if chosen==0 else Color(accent,0.55))
    for z in b.danger:
        var col=Color("a355ff") if region==1 else Color("ff5424")
        var progress=1-z.ttl/z.duration
        disc(z.pos,z.radius,Color(col,0.35))
        draw_arc(z.pos,z.radius,0,TAU,32,col,3)
        draw_arc(z.pos,z.radius*progress,0,TAU,32,IVORY,2)
        for j in 6:
            var angle=j*TAU/6.0+b.time
            if region==1:draw_arc(z.pos,z.radius*0.7,angle,angle+0.6,8,Color.AQUA,3)
            else:draw_line(z.pos,z.pos+Vector2.RIGHT.rotated(angle)*z.radius*0.8,GOLD,2)
    for link in b.links:
        var a=link[0]
        var end=link[1]
        if not projected.intersects(Rect2(a,end-a).abs().grow(6)):continue
        draw_line(a,end,Color("39201090"),6)
        draw_line(a,end,Color(1,0.84,0.42,0.65+0.24*sin(b.time*7)),2)
    for fx in b.effects:
        if fx.has("style") and projected.grow(360).has_point(fx.pos):draw_spell(fx,accent)
    var closest=b.building()
    for t in b.trees:
        if not visible_trees.has_point(t.pos):continue
        if is_same(closest,t):
            draw_arc(t.pos,28,0,TAU,24,GOLD,3)
        sprite(1,t.pos+Vector2(0,8),3+t.level,Color.PINK if t.hit>0.66 else Color.WHITE)
        if low_detail and t.hp==t.maxhp and t.level==1:continue
        draw_rect(Rect2(t.pos.x-16,t.pos.y+11,32,4),Color.BLACK)
        draw_rect(Rect2(t.pos.x-16,t.pos.y+11,32.0*t.hp/t.maxhp,4),Color.GREEN_YELLOW)
        for star in t.level:disc(t.pos+Vector2(8*star-4*(t.level-1),20),2.5,GOLD)
    var ready=false
    for e in b.foes:
        if e.kind==3 and not b.boss and e.pos==b.THRONE:continue
        if b.player.distance_to(e.pos)<b.spell_radius() and b.targetable(e):ready=true
        if not visible_trees.has_point(e.pos) and e.rush<=0.32 and e.aim<=0:continue
        if e.rush>0.32 or e.aim>0:
            draw_dashed_line(e.pos,e.lock,Color.ORANGE_RED if e.rush>0 else GOLD,4,9)
            draw_arc(e.lock,20,0,TAU,24,Color.ORANGE_RED,3)
        if e.bound>0:draw_arc(e.pos,28,0,TAU,20,accent,3)
        sprite([2,3,4,5,8,9][e.kind],e.pos+Vector2(0,(45 if e.kind==3 else 18)+sin(b.time*9+e.pos.x*0.03)*3),3,Color(3,2,2) if e.hit>0 else Color.WHITE,e)
        if e.variant!="":label(e.variant,e.pos.x,e.pos.y-38,13,Color("ffb68a"))
        if e.elite or e.siege:
            draw_arc(e.pos,42,0,TAU,30,Color.ORANGE_RED,3)
            var title_y=e.pos.y-96
            if (camera*Vector2(e.pos.x,title_y)).y<175:title_y=e.pos.y+42
            draw_rect(Rect2(e.pos.x-40,title_y-10,80,20),Color("22161cdd"))
            label("Осада" if e.siege else "Воевода",e.pos.x,title_y,14,GOLD)
        if e.kind!=3 and (e.elite or e.hp<e.max_hp):
            draw_rect(Rect2(e.pos.x-15,e.pos.y+19,30,4),Color.BLACK)
            draw_rect(Rect2(e.pos.x-15,e.pos.y+19,30.0*maxf(0,e.hp)/e.max_hp,4),GOLD if e.elite else Color.AQUA if e.armor else Color.SALMON)
    if ready and b.energy>=b.cost and b.pulse<=0 and (chosen in [0,1] or b.skill>0):
        draw_arc(b.player,b.spell_radius(),0,TAU,64,Color(accent,0.42),2)
    if b.shield>0:draw_arc(b.player,55,0,TAU,32,accent,3)
    sprite(0,b.player+Vector2(0,31+sin(b.time*6)*2),3,Color(1,1,1,0.48) if b.immune>0 and int(b.immune*10)%2 else Color.WHITE)
    for fx in b.effects:
        if not fx.has("style") and (fx.has("end") or projected.grow(200).has_point(fx.pos)):draw_spell(fx,accent)
    for s in b.sparks:
        if not visible_trees.has_point(s.pos):continue
        var p=s.pos+Vector2.UP*minf(22,s.age*100)
        if s.age<0.25:label("+%d"%s.value,p.x,p.y-19,15,Color.AQUA)
        if low_detail:
            gem(p,Vector2(5,8),Color.AQUA)
            continue
        draw_line(p,p+Vector2.DOWN*14,Color("39eaff88"),4)
        gem(p,Vector2(8,12),Color("10325b"))
        gem(p,Vector2(6,10),Color("21eaff"))
        gem(p+Vector2(-1,-2),Vector2(2,5),Color.WHITE)
    var drawn=0
    for s in b.bolts:
        if not visible_trees.has_point(s.origin) and not visible_trees.has_point(s.target.pos):continue
        var p=s.origin.lerp(s.target.pos,clampf((b.time-s.start)/(s.impact-s.start),0,1))
        if not visible_trees.has_point(p):continue
        var tail=p-p.direction_to(s.target.pos)*minf(32,p.distance_to(s.origin))
        if not low_detail:draw_line(tail,p,Color("30180d"),6)
        draw_line(tail,p,Color("ffae29"),3)
        gem(p,Vector2(5,5),Color("fff1a2"))
        drawn+=1
        if drawn>=(8 if low_detail else 24):break
    for m in b.missiles:
        if not visible_trees.has_point(m.pos):continue
        var hue=[Color.MEDIUM_PURPLE,Color.GREEN_YELLOW,Color.ORANGE,Color.SLATE_GRAY][m.style]
        draw_line(m.pos,m.pos-m.vel*0.18,Color(hue,0.67),10)
        disc(m.pos,13,Color("4d101c"))
        disc(m.pos,11,hue)
        disc(m.pos+Vector2(-2,-2),5,Color.LIGHT_YELLOW)
    draw_set_transform(Vector2.ZERO)
    for e in b.foes:
        if e.kind==3 and b.engaged:
            box(316,53,328,30)
            draw_rect(Rect2(323,60,314.0*e.hp/b.lord_hp,16),Color.FIREBRICK)
            label(Battle.LORDS[region]+" • %d / %d"%[ceili(e.hp),ceili(b.lord_hp)],480,68,16)
            box(311,112,338,25)
            if b.practice:
                label("6/6  Печати • бей магией",448,124,14,GOLD)
                label("Пропустить",603,124,12)
            else:label("Отступление • потеряно %d из %d зон"%[b.lost.size(),int(b.COUNT/2)+1],480,124,14,GOLD)
            if b.sealed(e):
                box(320,83,320,28,true)
                label("Печать • ударь умением",480,97,16,GOLD)
                draw_arc(camera*e.pos,92,0,TAU,44,Color.AQUA,4)
    box(12,10,262,39)
    draw_rect(Rect2(33,17,220,25),Color("502734"))
    draw_rect(Rect2(33,17,220.0*b.hp/b.max_hp,25),Color("299655") if b.buff and b.time-b.last_damage>=4 else Color("b02529"))
    var extra_hp=b.max_hp-b.base_health if b.home_active else 0
    var hp_text="%d / %d"%[ceili(b.hp),b.max_hp]
    if extra_hp>0:hp_text+="  (%s +%d)"%[b.SOURCES[b.hero].to_lower(),extra_hp]
    label(hp_text,143,29,14 if extra_hp>0 else 17)
    if b.buff and b.hp<b.max_hp:
        box(20,54,220,26)
        label("+%d здоровья в секунду"%b.local_healing() if b.time-b.last_damage>=4 else "Лечение через %d с"%ceili(4-b.time+b.last_damage),130,67,14,Color.GREEN_YELLOW)
    if b.blocks>0:
        gift_icon(5,298,29,35)
        label(str(b.blocks),327,29,18,GOLD)
    box(361,10,238,39)
    label("Владения   %d / %d" % [b.owned.size(),b.COUNT],480,29,16)
    box(747,10,201,39)
    box(646,10,94,39)
    label("Пауза",693,29,15)
    label("Энергия   "+str(b.energy),848,29,18,Color.AQUA)
    if not b.practice:
        box(243,53,78,29)
        label("%s +%.1f%%"%[b.SOURCES[b.hero],b.forest_bonus()],282,67,10,GOLD)
    if not b.engaged:
        box(324,53,312,29)
        var guard="Воевода %d с"%maxi(0,ceili(b.next_guard-b.time)) if not b.boss else "Логово открыто"
        if b.practice:label("Обучение   •   3 × 3",480,67,15,GOLD)
        else:
            label(guard+"   •   Босс +%.1f%%"%((b.boss_factor()-1.0)*100),480,67,14,GOLD)
        if b.sleeping!=null:
            box(301,86,358,27)
            label(("Босс лечится" if b.sleeping.pos==b.THRONE else "Босс отступает")+" • %d / %d"%[b.sleeping.hp,b.sleeping.max_hp],480,99,14,GOLD)
        elif closest!=null:
            box(301,86,358,27)
            var link_text="Древни %d/3 • собери тройку"%closest.network
            if closest.network==3:link_text="%s +%.2f%% • урон +%d%% • ОЗ +%d/с"%[b.SOURCES[b.hero],(4+b.healing_cells[closest.cell])*b.affinity(),b.healing_cells[closest.cell]*10,b.healing-3+b.healing_cells[closest.cell]]
            label(link_text,480,99,14,IVORY)
    for x in [12,328,644]:box(x,489,304,40)
    var offer=b.offer()
    button_cost("E   "+offer[0],164,offer[1],0)
    button_cost("Пробел   "+b.skill_name(b.skill),480,b.cost,b.pulse)
    if closest!=null:
        button_cost("R   Улучшить до "+("II" if closest.level==1 else "III") if closest.level<3 else "Максимум • III",796,6*closest.level if closest.level<3 else 0,0)
    else:
        label("R   Улучшить у постройки",796,500,15)
        label("Атака +%d%%   •   Магия +%d"%[b.fire_speed+b.haste(b.energy),b.rank()],796,519,13,accent)
    for i in 3:
        var x=325+i*104
        var locked=b.peak<Battle.SKILL_UNLOCK[i]
        box(x,438,102,44,b.skill==i)
        label("%d %s"%[i+1,b.skill_name(i)],x+51,451,13,GOLD if b.skill==i else IVORY)
        var text="Земли %d"%Battle.SKILL_UNLOCK[i] if locked else ("%d с"%ceili(b.skill_timers[i]) if b.skill_timers[i]>0 else "Готово")
        label(text,x+51,469,12,Color.GRAY if locked else Color.AQUA)
    if lesson and b.state=="play" and not b.engaged:draw_lesson()
    elif b.notice>0:
        box(276,396,408,33)
        label(b.message,480,412,16)
    elif b.time<10:
        box(230,396,500,33)
        label("Враги идут из логова • строй до 3 баз на участке",480,412,16)
    elif b.time<16:
        box(231,396,498,33)
        label("Веди пальцем слева • удар справа" if touch else "WASD — движение   •   E — захват   •   Пробел — магия",480,412,15)
    if show_fps:label("%d FPS"%Engine.get_frames_per_second(),900,178,15,IVORY)
    if b.time>=map_at or expanded!=map_expanded:
        map_at=b.time+0.2
        map_expanded=expanded
        radar.queue_redraw()
    if touch and b.state=="play" and not expanded:
        disc(anchor,53,Color("14101ea0"))
        draw_arc(anchor,53,0,TAU,32,IVORY,2)
        disc(anchor+stick*36,20,Color("ffdd98df"))
        for i in 2:
            var pos=[Vector2(753,428),Vector2(870,389)][i]
            var r=[44,55][i]
            disc(pos,r,Color("1a1119e0"))
            draw_arc(pos,r,0,TAU,32,accent,3)
            label("Строить" if i==0 else b.skill_name(b.skill),pos.x,pos.y,17)
    if b.state!="play":overlay()

func button_cost(title,x,price,cd):
    var ready=price>0 and b.energy>=price and cd<=0
    if price>0:title+="  ·  %d эн."%price
    label(title,x,500 if price else 509,15,GOLD if ready else IVORY)
    if price>0:
        var detail="После   +%d%% к темпу атаки"%b.haste(b.energy-price) if ready else "Не хватает %d энергии"%(price-b.energy)
        if cd>0:detail="Перезарядка   %d с"%ceili(cd)
        label(detail,x,519,12,Color.LIGHT_BLUE)

func draw_terrain():
    var accent=Battle.COLORS[chosen]
    var arena_rect=Rect2(Vector2.ZERO,b.WORLD) if region!=2 else Rect2(0,-120,b.WORLD.x,b.WORLD.y+240)
    terrain.draw_texture_rect(ARENAS[region],arena_rect,false,Color("ded5f6") if region==0 else Color.WHITE)
    for y in b.grid.y:
        for x in b.grid.x:
            var cell=Vector2i(x,y)
            var rect=Rect2(b.FIELD.position+Vector2(cell)*Battle.CELL,Battle.CELL)

            if b.owned.has(cell):
                var shade=Color(["52921a99","147c8bde","b36628dd","65449eec"][chosen])
                if region>0:shade.a=0.28
                terrain.draw_rect(rect,shade)
                if region>0:terrain.draw_rect(rect,accent,false,2)
                if region==0 and not low_detail:
                    terrain.draw_texture_rect(moss,rect,false,Color(1,1,1,0.45) if chosen==0 else Color(accent,0.27))
            if b.lost.has(cell):
                terrain.draw_rect(rect,Color("bc182c64"))
                terrain.draw_rect(rect,Color.SALMON,false,3)
            if cell==b.LAIR and not b.boss:
                terrain.draw_rect(rect,Color("220e25ce"))
                terrain.draw_rect(rect,Color.FIREBRICK,false,5)
                for j in 7:
                    var a=rect.position+Vector2(32+j*60,0)
                    terrain.draw_line(a,a+Vector2(0,315),Color("a14548"),5)

                var point=rect.get_center()
                terrain.draw_rect(Rect2(point.x-148,point.y-22,296,44),Color("1a1119"))
                terrain.draw_string(font,point+Vector2(-140,6),"Логово • нужно %d зон"%(b.COUNT-1),HORIZONTAL_ALIGNMENT_CENTER,280,16,IVORY)

            terrain.draw_rect(rect,Color(1,0.9,0.55,0.24),false,1)
            for corner in [rect.position,rect.end,Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)]:
                terrain.draw_rect(Rect2(corner-Vector2(4,4),Vector2(8,8)),GOLD)

func draw_radar():
    var unit=Vector2(82,60) if expanded else Vector2(144,68)/Vector2(b.grid)
    var origin=Vector2(480,270)-unit*Vector2(b.grid)*0.5 if expanded else Vector2(791,67)
    var actor=camera*b.player
    if b.boss:
        for e in b.foes:
            if e.kind==3:
                var lord=camera*e.pos
                if lord.x>675:map_left=true
                elif lord.x<285:map_left=false
    else:map_left=false
    if actor.y<245:
        if actor.x>705:map_left=true
        elif actor.x<255:map_left=false
    if not expanded and map_left:origin.x=25
    var factor=unit/Battle.CELL
    var bounds=Rect2(origin,unit*Vector2(b.grid))
    radar.draw_rect(bounds.grow(6),Color("180f19"))
    radar.draw_rect(bounds.grow(5),Color("ad7646"),false,2)
    var current_cell=b.sector()
    for y in b.grid.y:
        for x in b.grid.x:
            var cell=Vector2i(x,y)
            var rect=Rect2(origin+Vector2(cell)*unit,unit).grow(-1)
            radar.draw_rect(rect,Color("7aaa3e") if b.owned.has(cell) else Color("d43331") if b.lost.has(cell) else Color("694260"))
            if b.home_active and cell==Vector2i.ZERO:radar.draw_circle(rect.get_center(),3,Color.WHITE)
            if b.home_active and cell!=b.LAIR and not b.owned.has(cell) and b.adjacent(cell):radar.draw_rect(rect,Color("9cde86"),false,1)
            if cell==b.LAIR and not b.owned.has(cell):
                radar.draw_rect(rect,Color("e0522f") if b.boss else Color("27131e"))
                radar.draw_line(rect.position,rect.end,GOLD,2)
                radar.draw_line(rect.position+Vector2(rect.size.x,0),rect.position+Vector2(0,rect.size.y),GOLD,2)
            if cell==current_cell:radar.draw_rect(rect,GOLD,false,2)
    if expanded:
        for link in b.links:radar.draw_line(origin+(link[0]-b.FIELD.position)*factor,origin+(link[1]-b.FIELD.position)*factor,GOLD,2)
        for t in b.trees:radar.draw_circle(origin+(t.pos-b.FIELD.position)*factor,4,Color.WHITE if t.hit<=0 else Color.RED)
    var view=projected.intersection(b.FIELD)
    radar.draw_rect(Rect2(origin+(view.position-b.FIELD.position)*factor,view.size*factor),Color(1,1,1,0.55),false,1)
    var marked={}
    for e in b.foes:
        if e.kind==3 and not b.boss and e.pos==b.THRONE:continue
        if not expanded and not e.siege and not e.elite and e.kind!=3:
            var tile=Vector2i((e.pos/120).floor())
            if marked.has(tile):continue
            marked[tile]=true
        var dot=origin+(e.pos-b.FIELD.position)*factor
        radar.draw_circle(dot.clamp(bounds.position,bounds.end),5 if e.kind==3 or e.elite or e.siege else 2,GOLD if e.elite else Color("ff9900") if e.siege else Color("ff4433"))
    var me=origin+(b.player-b.FIELD.position)*factor
    radar.draw_circle(me,5,Color.BLACK)
    radar.draw_circle(me,3,Color.WHITE)
    var center=bounds.get_center().x
    radar.draw_rect(Rect2(center-75,bounds.end.y+6,150,26),Color("1a1119"))
    radar.draw_string(font,Vector2(center-75,bounds.end.y+24),"Tab   Карта",HORIZONTAL_ALIGNMENT_CENTER,150,14,IVORY)

func gift_icon(id,x,y,size):
    var cell=GIFTS.get_size()/Vector2(3,2)
    draw_texture_rect_region(GIFTS,Rect2(x-size*0.5,y-size*0.5,size,size),Rect2(Vector2(id%3,floori(id/3.0))*cell,cell))

func overlay():
    draw_rect(Rect2(0,0,960,540),Color(0.02,0.03,0.1,0.64))
    box(90,82 if b.state=="gift" else 106,780,352 if b.state=="gift" else 328)
    if b.state=="gift":
        label("Выбери дар" if b.slain<=b.gifts else "Выбери дар • осталось %d"%(b.slain-b.gifts+1),480,113,30,GOLD)
        for i in 3:
            var x=226+i*244
            var id=b.choices[i]
            box(x-115,142,230,217,cursor==i)
            gift_icon(id,x,211,119)
            label(Battle.GIFT_NAMES[id],x,292,19,GOLD)
            label(Battle.GIFT_EFFECTS[id],x,329,16)
        label("Нажми на дар" if touch else "Нажми на дар или выбери стрелками и нажми Enter",480,395)
    else:
        if b.practice and b.state!="pause":
            label("Обучение пройдено!" if b.state=="win" else "Попробуй ещё раз",480,178,32,GOLD)
            label("Учебный бой не влияет на рекорды и листья",480,255,18)
            box(191,352,275,58,true)
            box(494,352,275,58)
            label("Завершить" if b.state=="win" else "Повторить",328,381,18,GOLD)
            label("В меню",631,381,18)
            return
        label({"pause":"Передышка","win":"Три земли спасены!" if completed_now else "Земля спасена","loss":"Поражение"}[b.state],480,176,36,GOLD)
        if b.state!="pause":label("Побеждено теней   •   "+str(b.kills),480,242,22)
        if b.state!="pause":label("Листья +%d  •  из них за убийства %d"%[reward,int(b.kills/10.0)] if profile.error==OK else "Ошибка сохранения",480,270,17,GOLD)
        if b.state=="pause":
            label("WASD   Идти      E   Строить      R   Улучшить      Tab   Карта",480,217,16)
            label("1–3   Выбрать навык     Пробел   Удар     Q   Сменить",480,244,16)
            label("Тройка лечит +%d / %d / %d ОЗ/с после 4 с без урона."%[b.healing-2,b.healing-1,b.healing],480,271,16)
            var k=b.affinity()
            label("%s • урон и ОЗ • +%.2f%% за древня • тройка +%.2f/%.2f/%.2f%%"%[b.POWERS[b.hero],k,5*k,6*k,7*k],480,294,14,GOLD)
            for i in 6:
                gift_icon(i,270+80*i,325,31)
                label("×%d"%b.inventory.count(i),298+80*i,325,13)
        else:
            label("Участки   %d / %d     •     Время   %02d:%02d"%[b.owned.size(),b.COUNT,int(b.time/60),int(b.time)%60],480,314,19)
        box(191,352,275,58,true)
        box(494,352,275,58)
        label("Продолжить   Esc" if b.state=="pause" else ("Выбор героя   Enter" if b.state=="win" else "Ещё раз   Enter"),328,381,18,GOLD)
        label("В меню   M" if b.state=="pause" else "В меню   Esc",631,381,18)

func smoke():
    var capture=AudioEffectCapture.new()
    AudioServer.add_bus_effect(0,capture)
    var key=InputEventKey.new()
    key.physical_keycode=KEY_ENTER
    key.pressed=true
    _input(key)
    set_physics_process(false)
    var folder=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://build")
    for h in [-1,0,1,2,3]:
        if h>=0:profile.cfg.set_value("hero_"+str(h),"open",true)
        if h>=0:
            page="heroes"
            chosen=h
            _input(key)
            _input(key)
            b.rng.seed=42
            for i in 1400:
                if i in [390,950]:b.plant()
                b.step(1.0/60,Vector2.RIGHT if i>=410 and i<550 else Vector2.DOWN if i>950 and i<1000 else Vector2.ZERO)
        queue_redraw()
        await RenderingServer.frame_post_draw
        var filename=["test.png","kikimora.png","domovoy.png","yaga.png","select.png"][h]
        get_viewport().get_texture().get_image().save_png(folder.path_join(filename))
        if h>=0:
            b=Battle.new(h)
            b.spawn=100
            b.energy=20
            b.notice=0
            for j in 6:
                b.summon(2)
                b.foes.back().pos=b.player+Vector2.RIGHT.rotated(j*TAU/6)*138
            b.foes[0].hp=0
            b.roots()
            for tick in 12:b.step(1.0/60,Vector2.RIGHT)
            queue_redraw()
            await RenderingServer.frame_post_draw
            get_viewport().get_texture().get_image().save_png(folder.path_join("spell%d.png"%h))
    chosen=0
    region=0
    start()
    b.energy=100
    b.player=Vector2(970,780)
    for offset in [Vector2(-210,0),Vector2(-105,-96),Vector2(94,-96),Vector2(105,57)]:
        b.player+=offset
        b.plant()
        b.player-=offset
    b.send_guard()
    b.foes[0].pos=b.player+Vector2(248,16)
    b.foes[0].left=true
    b.foes[0].travel=30
    b.notice=0
    queue_redraw()
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(folder.path_join("network.png"))
    for p in ["training","yard","settings","info","lands","marsh","bridge","gift","touch","pause"]:
        page=p
        if p=="touch":
            page="battle"
            touch=true
            b.state="play"
        if p=="pause":
            page="battle"
            b.state="pause"
        if p=="gift":
            page="battle"
            b.state="gift"
        if p in ["marsh","bridge"]:
            region=Battle.IDS.find(p)
            chosen=1 if region==1 else 0
            start()
            b.player=b.THRONE-Vector2(62,0)
            b.energy=10
            b.ward=3
            b.summon(3)
            b.boss=true
            b.notice=0
            for y in b.grid.y:
                for x in b.grid.x:
                    if Vector2i(x,y)!=b.LAIR:b.owned[Vector2i(x,y)]=true
            b.foes[0].pos=b.player+Vector2(165,40)
            b.event_timer=0
            b.special_timer=0
            for i in 24:b.step(1.0/60,Vector2.UP)
        queue_redraw()
        await RenderingServer.frame_post_draw
        get_viewport().get_texture().get_image().save_png(folder.path_join(p+".png"))
    audio.play("win")
    await get_tree().create_timer(0.07).timeout
    var peak=0.0
    for sample in capture.get_buffer(capture.get_frames_available()):
        peak=maxf(peak,absf(sample.x))
    print("Audio peak ",peak)
    if peak<=0:push_error("No output from audio bus")
    AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    shutdown()

func shutdown():
    set_process_input(false)
    set_physics_process(false)
    audio.set_process(false)
    for channel in audio.channels:
        channel.stop()
        channel.stream=null
    await get_tree().create_timer(0.16).timeout
    get_tree().quit()

func gem(p,v,col):
    draw_texture_rect(diamond_stamp,Rect2(p-v,v*2),false,col)

func draw_spell(fx,accent):
    if fx.has("end"):
        var points=PackedVector2Array([fx.pos])
        var normal=fx.pos.direction_to(fx.end).orthogonal()
        for j in range(1,8):
            points.append(fx.pos.lerp(fx.end,j/8.0)+normal*11*sin(j*4.1+fx.ttl*57))
        points.append(fx.end)
        draw_polyline(points,Color(accent,0.65),9)
        draw_polyline(points,Color.WHITE,3)
        return
    var style=fx.get("style",-1)
    var t=1-fx.ttl/(0.65 if style>=0 else 0.38)
    var r=fx.radius*(1-pow(1-t,3))
    var opacity=minf(1,(1-t)*3)
    var p=fx.pos
    match style:
        0:
            # Branching roots with a bright growing tip
            for j in 10:
                var d=Vector2.RIGHT.rotated(TAU*j/10)
                var n=d.orthogonal()
                var branch=PackedVector2Array([p])
                for k in range(1,8):
                    branch.append(p+d*r*k/7+n*sin(k*1.65+j)*8)
                draw_polyline(branch,Color(Color("26130d"),opacity),11)
                draw_polyline(branch,Color(Color("be773e"),opacity),6)
                draw_polyline(branch,Color(Color("ffde81"),opacity),2)
                for k in [3,5,7]:
                    var point=branch[k]
                    var side=n*(1 if (j+k)%3 else -1)
                    var tip=point+side*15+d*12
                    draw_colored_polygon([point,point+side*11,tip,point+d*10],Color(Color("61943b"),opacity))
                    draw_line(point,tip,Color(Color("cef385"),opacity),2)
        1:
            for j in 6:
                var path=PackedVector2Array()
                for k in 32:
                    var a=TAU*j/6+t*5+k*0.064
                    path.append(p+Vector2.RIGHT.rotated(a)*r*(1.0-k/38.0))
                draw_polyline(path,Color(Color("0e526f"),opacity),10)
                draw_polyline(path,Color(accent,opacity),4)
                gem(path[0],Vector2(5,9),Color(Color.WHITE,opacity))
        2:
            for j in 8:
                var a=j*TAU/8
                draw_arc(p,r,a+0.05,a+0.73,14,Color(accent,opacity),8)
                var point=p+Vector2.RIGHT.rotated(a)*r
                gem(point,Vector2(12,18),Color(GOLD,opacity))
                gem(point,Vector2(6,11),Color(Color.FIREBRICK,opacity))
            draw_arc(p,58,0,TAU,32,GOLD,4)
        3:
            disc(p,r,Color(0.46,0.08,0.65,0.29*opacity))
            for j in 32:
                var point=p+Vector2.RIGHT.rotated(j*2.4)*r*(0.2+0.8*(j%9)/8.0)-Vector2(0,42*t)
                var size=(6+j%7)*sin(PI*t)
                disc(point,size,Color(accent,opacity))
                disc(point+Vector2(-2,-2),size*0.45,Color(Color.WHITE,opacity))
        4:
            for j in 20:
                var a=j*TAU/20+t*2
                draw_arc(p,r*(1-j%4*0.15),a,a+0.42,12,Color(accent,opacity),5)
                var tip=p+Vector2.RIGHT.rotated(a)*r
                draw_line(tip-Vector2(22,60),tip,Color(Color.WHITE,opacity),2)
        _:
            draw_arc(p,r,0,TAU,32,Color(Color.ORANGE_RED if fx.has("enemy") else accent,opacity),4)
