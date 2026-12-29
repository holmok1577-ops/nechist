extends RefCounted

const NAMES=["Костёр","Мастерская","Сад","Кузница","Родник","Кольчуга"]
const YARD_STEP=[25,4,5,2.5,2,5]
const YARD_LABELS=["к запасу здоровья","к прочности древней","энергии на старте","к силе стрел","ОЗ/с в лечебной зоне","% защиты"]

func yard_bonus(i):
    return YARD_STEP[i]*level(i)

func yard_text(i):
    var amount="+"+str(yard_bonus(i))
    if level(i)<CAP:amount+=" → +"+str(yard_bonus(i)+YARD_STEP[i])
    return amount+("" if i==5 else " ")+YARD_LABELS[i]

const PRICES=[8,4,5,10,5,8]
const CAP=4
const HERO_CAP=8
var price_percent=100

func migrate():
    if cfg.get_value("yard","progression",1)>=2:return
    for h in 4:
        var section="hero_"+str(h)
        for i in 7:
            var key="skill_"+str(i)
            if cfg.has_section_key(section,key):
                cfg.set_value(section,key,mini(8,2*talent(h,i)))
    cfg.set_value("yard","progression",2)

func development(h):
    var total=0
    for i in 6:total+=level(i)
    for i in TRAIN.size():total+=talent(h,i)
    return total
var cfg=ConfigFile.new()
var path
var error=OK

func _init(location="user://records.cfg"):
    path=location
    if FileAccess.file_exists(path):error=cfg.load(path)
    if error==OK:migrate()

var demo=false
var cloud=false
var preview=false

func bind_web():
    var parent=JavaScriptBridge.get_interface("window").parent
    if parent.nechistProfile==null:return
    demo=parent.nechistDemo==true
    cloud=true
    cfg.clear()
    error=OK
    var data=JSON.parse_string(parent.nechistProfile)
    for section in data:
        for key in data[section]:
            var v=data[section][key]
            cfg.set_value(section,key,int(v) if typeof(v)==TYPE_FLOAT else v)
    migrate()

func save():
    if error!=OK:return false
    if preview:return true
    if cloud:
        var data={}
        for section in cfg.get_sections():
            data[section]={}
            for key in cfg.get_section_keys(section):
                data[section][key]=cfg.get_value(section,key)
        var parent=JavaScriptBridge.get_interface("window").parent
        parent.saveNechist(JSON.stringify(data))
        return true
    error=cfg.save(path)
    return error==OK

func read(key,default_value=0):
    return cfg.get_value("yard",key,default_value)

func level(i):
    return read("level_"+str(i))

func price(i):
    return maxi(1,roundi(PRICES[i]*(1+level(i))*price_percent/100.0))

func buy(i):
    if error!=OK or level(i)>=CAP or read("leaves")<price(i):return false
    cfg.set_value("yard","leaves",read("leaves")-price(i))
    cfg.set_value("yard","level_"+str(i),level(i)+1)
    return save()

const COSTS=[0,50,100,150]
const TRAIN=[6,7,5,5,6,7,8,6,6]
const BENEFITS=["+1,5 к силе стрел","+2% защиты","+5 здоровья","+1 к урону","+1 к урону","+1 к урону","+5 п.п. пробивания","+5% к темпу стрельбы","+2,5% к скорости"]

func unlocked(h):
    return h==0 or cfg.get_value("hero_"+str(h),"open",false)

func talent(h,i):
    return cfg.get_value("hero_"+str(h),"skill_"+str(i),0)

func tuition(h,i):
    return maxi(1,roundi(TRAIN[i]*(talent(h,i)+1)*price_percent/300.0))

func purchase(h,i=-1):
    if error!=OK or h<0 or h>=4 or i< -1 or i>=TRAIN.size():return false
    if i==-1:
        if unlocked(h):return false
    elif not unlocked(h) or talent(h,i)>=HERO_CAP:return false
    var cost=(0 if demo else COSTS[h]) if i==-1 else tuition(h,i)
    if read("leaves")<cost:return false
    var prior=cfg.encode_to_text()
    var section="hero_"+str(h)
    cfg.set_value("yard","leaves",read("leaves")-cost)
    if i==-1:cfg.set_value(section,"open",true)
    else:cfg.set_value(section,"skill_"+str(i),talent(h,i)+1)
    if save():return true
    cfg.clear()
    cfg.parse(prior)
    return false

func apply(b):
    b.pierce=5*talent(b.hero,6)
    var h=b.hero
    b.max_hp=b.BASE_HP[h]+yard_bonus(0)+5*talent(h,2)
    b.power+=5*h+1.5*talent(h,0)
    b.fire_speed=5*talent(h,7)
    b.stride+=0.025*talent(h,8)
    b.resistance+=2*talent(h,1)
    for i in 3:b.skill_bonus[i]=talent(h,i+3)
    b.hp=b.max_hp
    b.max_building_hp+=yard_bonus(1)
    b.energy=5+yard_bonus(2)
    b.power+=yard_bonus(3)
    b.healing+=yard_bonus(4)
    b.resistance+=yard_bonus(5)
    if b.energy>0:b.message="Первый древень • нажми E"

func finish(b,region):
    var bonus=floori(maxi(b.peak,b.owned.size())/3.0)+b.slain+int(b.state=="win")*4
    bonus+=int(b.kills/10.0)
    if bonus==0 and b.kills>=5:bonus=1
    cfg.set_value("yard","leaves",read("leaves")+bonus)
    cfg.set_value(region,"best",maxi(b.kills,cfg.get_value(region,"best",0)))
    if b.state=="win":
        cfg.set_value(region,"wins",cfg.get_value(region,"wins",0)+1)
    save()
    return bonus
