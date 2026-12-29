extends RefCounted

const GRIDS=[Vector2i(6,4),Vector2i(7,4),Vector2i(6,5)]
var grid:Vector2i
var WORLD:Vector2
var FIELD:Rect2
const CELL = Vector2(432,315)
var COUNT:int
const LANDS=["Дремучий бор","Гнилые топи","Калинов мост"]
const IDS=["forest","marsh","bridge"]
const LORDS=["Вожак теней","Болотная царица","Змей Горыныч"]
const HEALTH=[480,600,720]
const RITES=["Шипы тени","Трясина","Огненный крест"]
var ritual=7.0
var skill_bonus=[0,0,0]

func spell_damage(i):
    return [[8,10,12,14][hero],14+2*hero,18+2*hero][i]+skill_bonus[i]+rank()+(2 if hero==3 and i>0 else 0)

func tower_hit(e,amount):
    if e.kind==3:
        e.half+=amount/(1.0+e.factor)
        amount=floori(e.half)
        e.half-=amount
    if amount>0:deal(e,amount,false,true)

const RULES=["Захвати 23 участка. Вожак ждёт на юго-востоке.",
    "Выходи из омутов до всплеска. Царица прыгает за тобой.",
    "Уходи с горящих рун. Горыныч выпускает три огненных шара."]
const AUTO_RANGE=145
var LAIR:Vector2i
var GATE:Vector2
var THRONE:Vector2
const DAMAGE=[10,8,22,30,16,18]
const SKILL_UNLOCK=[0,5,12]
var skill=0
var last_damage=-10.0
var regen=0.0
var ward=0
var engaged=false
var reinforce=0.5
var volley=0
var skill_timers=[0.0,0.0,0.0]
var pulse:
    get:return skill_timers[skill]
var cost:
    get:return [3,5,7][skill]
const REWARD=[1,1,3,20,2,2]
const WAVE_TYPES=[0,1,0,2,4,0,5,1,2,0,1,4,0,5]
var wave_number=0
var region=0
var danger=[]
var missiles=[]
var event_timer=12.0
var special_timer=2.0
var warnings=0
const NAMES = ["Леший","Кикимора","Домовой","Баба-яга"]
const SPELLS = ["Корни","Путы","Оберег","Зелье"]
const BUILDINGS = ["Древни","Прялки","Печи","Котлы"]
const COLORS = [Color("ffcf58"),Color("5ffff1"),Color("ff874e"),Color("dc94ff")]
const DETAILS = [
    "Удар корнями вокруг героя. Древни отвлекают врагов.",
    "Путы обездвиживают врагов. Прялки замедляют их рядом.",
    "Оберег защищает на 3 секунды и чинит печи. Печи прочнее.",
    "Взрыв в гуще врагов. Снаряды котлов задевают соседние цели."
]
var hero := 0
var travel=0.0
var walking=false
var cast_flash=0.0
var shield := 0.0
var max_building_hp := 10

var practice=false
var lord_hp=480
var pierce=0
var healing_cells={}
const BOSS_WAVE=0.002
func boss_factor():
    return 1.0 if practice else 1.0+wave_number*BOSS_WAVE

func boss_armor(factor):
    # Scale the armor rating, keeping damage positive even on very long runs.
    return 0.4*factor/(0.6+0.4*factor)

var guard_bonus=0
const GUARD_RATE=[2.0,1.5,1.0]

func _init(who=0,land=0,training=false):
    practice=training
    lord_hp=48 if practice else HEALTH[land]
    hero=who
    region=land
    next_guard=45.0*GUARD_RATE[region]
    grid=Vector2i(3,3) if practice else GRIDS[land]
    assert(grid.x<=7 and grid.y<=7)
    COUNT=grid.x*grid.y
    FIELD=Rect2(Vector2(144,180),Vector2(grid)*CELL)
    WORLD=FIELD.end+FIELD.position
    LAIR=grid-Vector2i.ONE
    GATE=FIELD.end-CELL
    THRONE=GATE+CELL*0.5
    player=FIELD.position+CELL*0.5
    if hero==2:max_building_hp=14
var player:Vector2
var owned := {}
var boss := false

func sector():
    return sector_at(player)

func sector_at(pos):
    return Vector2i(((pos-FIELD.position)/CELL).floor()).clamp(Vector2i.ZERO,LAIR)
var hp=100.0
var max_hp := 100
var power=10.0
var fire_speed=0
var tuning={}
var balance_id=0
var builds=0
var distant_clock=0.0
var distant_tick=false
var mob_bins={}

func rate(key):
    return tuning.get(key,100)*0.01

func index_foes():
    mob_bins.clear()
    for e in foes:
        var key=Vector2i((e.pos/288).floor())
        if not mob_bins.has(key):mob_bins[key]=[]
        mob_bins[key].append(e)

func in_range(pos):
    var key=Vector2i((pos/288).floor())
    var candidates=[]
    for x in range(key.x-1,key.x+2):
        for y in range(key.y-1,key.y+2):
            var cell=Vector2i(x,y)
            if mob_bins.has(cell):candidates.append_array(mob_bins[cell])
    return candidates
var bark := 0
var energy := 0
var sparks := []

var time := 0.0
var spawn := 0.3
var shot := 0.0

var immune := 0.0
var kills := 0
var gifts := 0
const GIFT_NAMES=["Перо Жар-птицы","Живая вода","Сила земли","Сапоги-скороходы","Веретено","Дубовый щит"]
const GIFT_EFFECTS=["+5 к силе стрел","+35 здоровья, +3 эн.","+2 к урону построек","+12% к скорости","−20% к перезарядке","Блокирует 2 удара"]

func guard_interval():
    return 55.0*GUARD_RATE[region]
var next_guard=45.0
var guards=0
var slain=0
var peak=0
var first_base=-1
var first_boss=-1
var captures_lost=0
var upgrades=0
var casts=[0,0,0]
var last_hit=""

var lost={}
var healing=3
var resistance=0
var links=[]
var slowing={}
var revision=0

func index_aura(t):
    if hero!=1 and t.level<2:return
    var cell=Vector2i((t.pos/256).floor())
    for x in range(cell.x-1,cell.x+2):
        for y in range(cell.y-1,cell.y+2):
            var key=Vector2i(x,y)
            if not slowing.has(key):slowing[key]=[]
            slowing[key].append(t.pos)

func slowed(pos):
    if slowing.is_empty():return false
    var key=Vector2i((pos/256).floor())
    if slowing.has(key):
        for center in slowing[key]:
            if pos.distance_squared_to(center)<13924:return true
    return false
var sleeping=null
var recovery=0.0

func rebuild():
    links.clear()
    revision+=1
    slowing.clear()
    for tree in trees:index_aura(tree)
    healing_cells.clear()
    forest_points=trees.size()
    var cells={}
    for t in trees:
        if not cells.has(t.cell):cells[t.cell]=[]
        cells[t.cell].append(t)
    for cell in cells:
        var group=cells[cell]
        for t in group:t.network=group.size()
        if group.size()!=3:continue
        # Two shortest edges connect all three defenders.
        var a=group[0].pos
        var b=group[1].pos
        var c=group[2].pos
        var ab=a.distance_squared_to(b)
        var ac=a.distance_squared_to(c)
        var bc=b.distance_squared_to(c)
        if ab>=ac and ab>=bc:
            links.append([a,c])
            links.append([b,c])
        elif ac>=bc:
            links.append([a,b])
            links.append([b,c])
        else:
            links.append([a,b])
            links.append([a,c])
        healing_cells[cell]=mini(group[0].level,mini(group[1].level,group[2].level))
        forest_points+=1+healing_cells[cell]
    forest_cells=cells.keys()
    refresh_forest()

func local_healing():
    var level=healing_cells.get(sector(),0)
    return healing-3+level if level>0 else 0

func break_tree(t):
    t.hp=0
    trees.erase(t)
    rebuild()
    if trees.any(func(a):return a.cell==t.cell):return
    if home_active and trees.is_empty():
        inventory.clear()
        power=base_power
        stride=base_stride
        blocks=0
        bark=0
        cooldown=1.0
        forest=0.0
    if home_active and t.cell==Vector2i.ZERO:
        tell("База ваша • лес утрачен, дары сброшены" if trees.is_empty() else "База ваша • восстанови древня")
        return
    owned.erase(t.cell)
    captures_lost+=1
    lost[t.cell]=true
    tell("Земля потеряна • подкрепление из логова")
    for k in 3:
        if foes.size()<36:spawn_regular(gate_point())
    if boss and lost.size()*2>COUNT:
        for e in foes:
            if e.kind==3:
                sleeping=e
                e.rush=0
                e.bound=0
        boss=false
        engaged=false
        recovery=0
        if sector()==LAIR:player.x=GATE.x-1
        danger.clear()
        missiles.clear()
        tell("Босс отступает • верни земли")
    if home_active and trees.is_empty():tell("Лес утрачен • дары сброшены")
    notice=4

func quarry(e):
    if e.siege and not trees.is_empty():e.hunting=false
    if e.hunting and e.threat<2:return null
    var best=null
    var distance=INF if e.siege else e.pos.distance_to(player)
    for t in trees:
        var d=e.pos.distance_to(t.pos)
        if d<distance:
            distance=d
            best=t
    if not e.hunting:
        if best==null:e.hunting=true
        return best
    if e.lure!=null and e.lure.hp>0 and e.lure.pos.distance_to(e.pos)<270 and e.threat>=2:
        e.hunting=false
        e.threat=0
        e.focus=e.lure
        e.hold=2.2
        return e.focus
    return null

var choices=[0,1,2]
var inventory=[]
var stride=1.0
var cooldown=1.0
var blocks=0
var state := "play"
var trees := []
var foes := []
var bolts := []
var effects := []
var buff := false
var message := "Накопи 5 энергии и нажми E"
var notice := 5.0
var rng := RandomNumberGenerator.new()

func tell(text):
    message = text
    notice = 1.6

func rank():
    return mini(6,floori(trees.size()/3.0))

func haste(balance):
    return clampi(balance,0,30)

func building():
    var near
    var best=116.0
    for t in trees:
        var d=player.distance_to(t.pos)
        if d<best:
            best=d
            near=t
    return near

func upgrade():
    if state!="play":return
    var t=building()
    if t==null:
        tell("Подойди к постройке")
        return
    if t.level>=3:
        tell("Высший уровень")
        return
    if energy<t.level*6:
        tell("Для улучшения нужно %d энергии"%(t.level*6))
        return
    energy-=6*t.level
    upgrades+=1
    t.level+=1
    rebuild()
    t.maxhp=roundi((max_building_hp+5*(t.level-1))*(1.3 if t.level==2 else 1.5))
    t.hp=t.maxhp
    tell("II • Радиус и замедление" if t.level==2 else "III • Двойной выстрел и атака осады")

var base_power=10.0
var base_stride=1.0
const SOURCES=["Лес","Болото","Очаг","Магия"]
const POWERS=["Сила леса","Сила болота","Сила очага","Сила магии"]
const BASE_HP=[100,115,130,145]
func affinity():
    return 1.0 if practice else float(BASE_HP[hero])/BASE_HP[0]

var forest=1.0
func forest_strength():
    if not home_active:return 1.0
    if trees.is_empty():return 0.0
    var shortest=2.0
    var point=(player-FIELD.position)/CELL
    for cell in forest_cells:
        var d=point-Vector2(cell)
        shortest=minf(shortest,d.distance_to(d.clamp(Vector2.ZERO,Vector2.ONE)))
        if shortest==0:return 1.0
    return maxf(0.3,1.0-0.35*shortest)

func forest_bonus():
    return forest_points*forest*affinity()

var forest_points=0
var forest_cells=[]
var base_health=0
func refresh_forest():
    forest=forest_strength()
    if not home_active:return
    var new_max=base_health+roundi(base_health*forest_bonus()/100.0)
    if new_max==max_hp:return
    # Preserve the health fraction without rounding on each boundary crossing.
    hp=clampf(float(hp)/max_hp*new_max,0.0,new_max)
    max_hp=new_max

func tree_multiplier(t):
    return 1.0+0.1*healing_cells.get(t.cell,0)

var home_active=false
func start_home():
    if practice or home_active:return
    base_health=max_hp
    home_active=true
    base_power=power
    base_stride=stride
    energy+=5
    plant()
    tell("База ваша навсегда • расширяй лес по сторонам")

func adjacent(cell):
    for step_dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
        if owned.has(cell+step_dir):return true
    return false

func offer():
    if sector()==LAIR:return ["Логово босса",0]
    if not owned.has(sector()) and sector()!=Vector2i.ZERO and not adjacent(sector()):
        return ["Нет общей границы",0]
    if lost.has(sector()):return ["Вернуть",4]
    if not owned.has(sector()):return ["Захватить",5 if practice else 5+owned.size()]
    var count=0
    for t in trees:
        if t.cell==sector():count+=1
    if count>=3:return ["Лимит 3 из 3",0]
    return ["Укрепить",6+4*count] if count else ["Восстановить",4]

func plant():
    if state!="play":return
    var action=offer()
    var price=action[1]
    if price==0:
        tell(action[0])
        return
    if trees.any(func(t):return t.pos.distance_to(player)<82):
        tell("Отойди дальше или нажми R")
        return
    if energy<price:
        tell("Не хватает энергии  •  %d" % (price-energy))
        return
    energy-=price
    builds+=1
    trees.append({pos=player,cell=sector(),network=1,group=0,mend=0.0,level=1,maxhp=max_building_hp,hp=max_building_hp,hit=0.0,cd=0.2})
    rebuild()
    if owned.has(sector()):
        tell("Участок укреплён")
        return
    if first_base<0:first_base=int(time)
    owned[sector()] = true
    lost.erase(sector())
    peak=maxi(peak,owned.size())
    tell("Земля возвращена   •   %d / %d" % [owned.size(),COUNT])
    if owned.size() in [5,12]:
        tell("Новый навык • "+skill_name(1 if owned.size()==5 else 2))
        notice=4
    if owned.size()==COUNT-1 and not boss:
        if first_boss<0:first_boss=int(time)
        boss=true
        engaged=true
        ritual=7.0
        if sleeping==null:
            ward=3
            summon(3)
        else:
            sleeping.hunting=false
            sleeping.rush=0
            sleeping=null
        tell("Босс вышел из логова!")
        notice=5

func skill_name(i):
    return [SPELLS[hero],"Молния","Буря"][i]

func select_skill(i):
    if peak<SKILL_UNLOCK[i]:
        tell("Нужно участков: %d"%SKILL_UNLOCK[i])
        return
    skill=i
    tell(["Умение героя","Молния • до 4 целей","Буря • удар по площади"][i])

func spell_radius():
    if skill!=0:return 315 if skill==1 else 270
    return [226,228,188,210][hero]*(1.0+rank()*0.05)

func targetable(e):
    return e.hp>0 and (e.kind!=3 or boss)

func sealed(e):
    return e.kind==3 and ward>0 and e.hp<=(lord_hp*ward/3.0)

func deal(e,damage,magic=false,structure=false):
    if not targetable(e):return
    if not structure:damage*=1.0+forest_bonus()*0.01
    if e.tier==3 and e.armor and e.max_hp-e.hp+damage>=3:e.armor=false
    if e.kind==3 and not structure and not practice:damage*=minf(1.0,1.0-boss_armor(e.factor)+pierce*0.01)
    if e.kind==3 and ward>0:
        var threshold=lord_hp*ward/3.0
        if e.hp<=threshold and magic:
            ward-=1
            tell("Печать разбита!")
        damage=minf(damage,e.hp-(lord_hp*ward/3.0))
    e.hp=maxf(0,e.hp-damage)
    if e.kind==3 and ward>0 and e.hp<lord_hp*ward/3.0+0.00001:e.hp=lord_hp*ward/3.0
    e.hit=0.12

func roots():
    if state!="play" or pulse>0:return
    if energy<cost:
        tell("Для умения нужно %d энергии"%cost)
        return
    var center=player
    var radius=spell_radius()
    if skill!=0:
        var targets=foes.filter(func(e):return targetable(e) and e.pos.distance_to(player)<radius)
        if targets.is_empty():
            tell("Враги слишком далеко")
            return
        cast_flash=0.48
        energy-=cost; casts[skill]+=1
        skill_timers[skill]=(6.0 if skill==1 else 10.0)*lerpf(1.0,cooldown,forest)
        targets.sort_custom(func(a,b):return a.pos.distance_to(player)<b.pos.distance_to(player))
        var origin=player
        if hero==2:shield=maxf(shield,0.8)
        for e in targets.slice(0,4 if skill==1 else targets.size()):
            deal(e,spell_damage(skill),true)
            e.armor=false
            if hero==0 and e.kind!=3:e.bound=1.0
            if hero==1:e.bound=0.55 if e.kind==3 else 2.8
            if skill==1:
                effects.append({pos=origin,end=e.pos,ttl=0.38,radius=0})
                origin=e.pos
            elif e.kind!=3:e.bound=maxf(e.bound,2.0)
        if skill==2:effects.append({pos=player,ttl=0.65,radius=radius,style=4})
        return
    if hero in [0,1] and not foes.any(func(e):return targetable(e) and player.distance_to(e.pos)<radius):
        tell("Враги слишком далеко")
        return
    if hero==3:
        var count=0
        for e in foes:
            if not targetable(e) or e.pos.distance_to(player)>320:continue
            var group=0
            for other in foes:
                if e.pos.distance_to(other.pos)<radius:group+=1
            if group>count:
                center=e.pos
                count=group
        if count==0:
            tell("Нет целей для зелья")
            return
    if hero==2:
        shield=3.0
        for t in trees:
            t.hp=minf(t.maxhp,t.hp+5)
    energy-=cost; casts[skill]+=1
    cast_flash=0.48
    skill_timers[0] = [5.0,6.0,9.0,4.5][hero]*lerpf(1.0,cooldown,forest)
    for e in foes:
        if targetable(e) and center.distance_to(e.pos)<radius:
            if hero==0 and e.kind!=3:e.bound=1.5
            if e.kind==4:e.armor=false
            if hero==1:e.bound=1.0 if e.kind==3 else 3.0
            deal(e,spell_damage(0),true)
            e.hit = 0.14
    effects.append({pos=center,ttl=0.65,radius=radius,style=hero})

func choose(i):
    if state != "gift": return
    inventory.append(choices[i])
    match choices[i]:
        0: power+=5
        1:
            hp = minf(max_hp,hp+35)
            energy += 3
        2: bark += 2
        3: stride=minf(1.6,stride+0.12)
        4: cooldown=maxf(0.4,cooldown*0.8)
        5: blocks+=2
    state = "play"
    offer_gift()

func invasion_point():
    # Only unclaimed ground. Even the final free sector has a corner over 240 units away.
    var best=null
    var score=INF
    for y in grid.y:
        for x in grid.x:
            var cell=Vector2i(x,y)
            if owned.has(cell) or cell==LAIR:continue
            var start=FIELD.position+Vector2(cell)*CELL
            for j in 8:
                var offset=Vector2(rng.randf(),rng.randf()) if j<4 else Vector2(j%2,int(j>=6))
                var point=start+Vector2(9,9)+(CELL-Vector2(18,18))*offset
                var distance=point.distance_to(player)
                if distance<235:continue
                var weight=absf(distance-340)+rng.randf_range(0,130)
                if weight<score:
                    score=weight
                    best=point
    return best

func summon(kind,origin=null):
    var pos=origin
    if kind==3:
        pos=THRONE
    elif pos==null:pos=invasion_point()
    if pos==null:return
    var factor=1.0 if practice else 1.0+region*0.06+guard_bonus*0.01+(wave_number*0.001*BASE_HP[region]/BASE_HP[0]+maxi(0,owned.size()-1)*0.005)*rate("growth")
    if kind==3:
        factor=boss_factor()
        lord_hp=48 if practice else HEALTH[region]*factor*rate("boss")
    var endurance=lord_hp if kind==3 else (3 if practice else [5,3,13,0,9,7][kind]*factor*rate("health"))
    foes.append({siege=false,variant="",tier=0,reach=0,physical=false,factor=factor,scan=0.0,seen=-1,nearest_tree=null,half=0,elite=false,hunting=false,lure=null,threat=0,hold=0.0,focus=null,pos=pos,travel=0.0,left=pos.x>player.x,hp=endurance,max_hp=endurance,kind=kind,hit=0.0,bound=0.0,armor=kind==4,
        throw_cd=1.0,aim=0.0,rush=0.0,lock=Vector2.ZERO,rest=0.0,speed=[103,151,78,[152,145,150][region],91,125][kind]})

func reinforcements():
    var count=0
    for e in foes:
        if e.kind!=3:count+=1
    if count>5:return
    for side in 2:
        var p=Vector2(FIELD.end.x+50,GATE.y+30) if side==0 else Vector2(GATE.x+32,FIELD.end.y+48)
        if player.distance_to(p)<155:p+=Vector2(0,210) if side==0 else Vector2(295,0)
        spawn_regular(p)
        if not practice:continue
        foes.back().hp=4*foes.back().factor*rate("health")
        foes.back().max_hp=foes.back().hp
        foes.back().speed=96+side*23
    reinforce=5.5

func gate_point():
    var a=GATE+Vector2(24,rng.randf_range(24,288))
    var b=GATE+Vector2(rng.randf_range(24,408),24)
    return a if a.distance_to(player)>b.distance_to(player) else b

func wave():
    if boss or foes.size()>=32:return
    if practice:
        for kind in [0,1]:
            summon(kind,gate_point())
            foes.back().speed=85
        wave_number+=1
        return
    var size=1 if wave_number==0 else mini(6,2+int(wave_number/12.0))
    for i in mini(size,32-foes.size()):
        spawn_regular(gate_point())
    wave_number+=1
    if sleeping!=null:
        var ratio=boss_factor()/sleeping.factor
        sleeping.factor=boss_factor()
        sleeping.hp*=ratio
        sleeping.max_hp*=ratio
        lord_hp=sleeping.max_hp

const KINDS=[0,1,4,2,1,5,1,4,2,2]
const CLASSES=["Тень","Стрелок","Щитоносец","Осада","Волхв","Матёрый волк","Лучник","Таран","Чародей","Требушет"]
var serial=0
var opened=1
func tiers():
    if practice:return 1
    var early=mini(3,1+int(time/(15.0*GUARD_RATE[region])))
    if early<3:return early
    if peak<8:return 3
    return mini(KINDS.size(),4+int((peak-8)/3.0))

func next_tier():
    var n=tiers()
    serial+=1
    if n>opened:
        opened+=1
        return opened
    if n==1:return 1
    if n==2:return 2 if serial%3==0 else 1
    if n>=3 and serial%maxi(14,14+owned.size())==0:return 1
    if n==3:return [1,2,3,2,3][serial%5]
    var floor_tier=maxi(2 if n>=3 else 1,n-3+mini(2,int(owned.size()/8.0)))
    var tier=n-(serial%(n-floor_tier+1))
    if n>=4 and serial%9==0:return 10 if n==10 else 4
    if n>=5 and serial%5==0:return 9 if n>=9 else 5
    if n>=3 and serial%3==0:return 8 if n>=8 else 6 if n>=6 else 3
    return tier

var siege_ready=0.0
func spawn_regular(pos):
    var tier=next_tier()
    if tier in [4,10]:
        var active=0
        for enemy in foes:
            if enemy.siege and enemy.hp>0:active+=1
        if time<siege_ready or active>=7:
            tier=3
        else:
            siege_ready=time+5.0
    summon(KINDS[tier-1],pos)
    var e=foes.back()
    e.tier=tier
    if practice:return
    e.speed+=mini(24,3*int(time/45))
    e.physical=tier in [3,6,8]
    e.siege=tier in [4,10]
    if tier>1:e.variant=CLASSES[tier-1]
    if e.siege:
        e.reach=254
        e.variant=""
        if serial%9!=0:tell("Осада • защити древней!")
    elif tier in [2,5,7,9]:e.reach=212
    e.hp=[5,4,11,14,3,17,6,21,5,21][tier-1]*e.factor*rate("health")
    e.max_hp=e.hp
    if tier==6:e.armor=true
    if tier==8:e.speed+=25

func send_guard():
    summon(2 if guards%2==0 else 4,gate_point())
    var e=foes.back()
    e.elite=true
    e.hp=42*e.factor*rate("health")
    e.max_hp=e.hp
    e.speed=135
    guards+=1
    next_guard=time+guard_interval()
    tell("Воевода вышел из логова!")
    notice=4
    warnings+=1

func hurt(amount,source="Удар"):
    if immune>0 or shield>0:return
    if practice:amount=5 if amount>=20 else 2
    immune=1.5
    if blocks>0:
        blocks-=1
        amount*=1.0-forest
        tell("Щит принял удар")
        if amount<=0:return
    last_hit=source
    last_damage=time
    hp=maxf(0,hp-maxf(1,amount*rate("damage")*(1.0-resistance*0.01)))
    if hp<=0:state="loss"

func mark(pos,radius,delay,leaper=null,factor=1.0):
    danger.append({factor=factor,pos=pos,radius=radius,ttl=delay,duration=delay,leaper=leaper})
    warnings+=1

func hazards(dt):
    event_timer-=dt
    if region>0 and event_timer<=0:
        event_timer=7.5 if region==2 else 9.0
        if region==1:mark(player,86,2.0)
        else:
            var axis=Vector2.RIGHT.rotated(time)
            for i in [-1,0,1]:mark(player+axis*i*123,51,1.55)
    for i in range(danger.size()-1,-1,-1):
        var z=danger[i]
        z.ttl-=dt
        if z.ttl<=0:
            if z.leaper!=null:z.leaper.pos=z.pos
            if player.distance_to(z.pos)<z.radius:hurt((22 if z.leaper!=null else 15)*z.factor,"Прыжок" if z.leaper!=null else "Опасная зона")
            effects.append({pos=z.pos,radius=z.radius,ttl=0.38,enemy=true})
            danger.remove_at(i)
        elif region==1 and player.distance_to(z.pos)<z.radius:
            player=player.move_toward(z.pos,dt*36)
    for i in range(missiles.size()-1,-1,-1):
        var m=missiles[i]
        m.pos+=dt*m.vel
        m.ttl-=dt
        if m.pos.distance_to(player)<22:
            hurt(m.damage,["Залп","Яд","Пламя","Камень"][m.style])
            missiles.remove_at(i)
        elif m.ttl<=0:missiles.remove_at(i)

func launch(origin,aim,spread,speed,damage,style):
    var dir=origin.direction_to(aim).rotated(spread)
    if dir.is_zero_approx():return
    var multiplier=boss_factor() if style!=3 else 1.0
    missiles.append({pos=origin,vel=dir*speed*multiplier,ttl=3.6,damage=damage*multiplier,style=style})

func boss_attack(e,dt):
    ritual-=dt*e.factor
    if ritual<=0:
        ritual=12.0 if ward>0 else 9.0
        tell(LORDS[region]+" • "+RITES[region])
        match region:
            0:
                var axis=e.pos.direction_to(player).orthogonal()
                if axis.is_zero_approx():axis=Vector2.RIGHT
                for i in [-1,0,1]:mark(player+axis*86*i,49,1.15,null,e.factor)
            1:
                mark(player,110,1.6,null,e.factor)
                for i in 8:launch(e.pos,e.pos+Vector2.RIGHT,i*TAU/8,143,12,1)
            2:
                mark(player,58,1.3,null,e.factor)
                for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
                    mark(player+d*105,54,1.3,null,e.factor)

    special_timer-=dt*e.factor
    if special_timer>0:return
    volley+=1
    special_timer=[3.3,4.4,3.2][region]*(0.8 if ward==0 else 1.0)
    warnings+=1
    if region==0:
        if volley%2==0:
            e.rush=1.22
            e.lock=player
        else:
            for angle in [-0.30,0.0,0.30]:
                launch(e.pos,player,angle,196,16,0)
        return
    if region==1:
        mark(player,75,1.35,e,e.factor)
        launch(e.pos,player,0.0,164,14,1)
    else:
        for i in [-1,0,1]:
            launch(e.pos,player,i*0.38,184,18,2)

func fire(origin, reach, damage, splash=false, skip=null, tower=null):
    var target
    var base_reach=reach
    for e in (in_range(origin) if tower!=null and not mob_bins.is_empty() else foes):
        if tower!=null and tower.level<(3 if e.siege else 2 if e.reach else 1):continue
        var d = origin.distance_to(e.pos)
        var limit=220 if tower==null and e.tier in [2,7] else base_reach
        if targetable(e) and not sealed(e) and d<limit and (target==null or d<reach) and not is_same(e,skip):
            target = e
            reach = d
    if target != null:
        bolts.append({tower=tower,origin=origin,target=target,power=damage,splash=splash,start=time,impact=time+maxf(0.001,(reach-9.0)/440.0)})
    return target

func step(dt,move):
    if state != "play": return
    cast_flash=maxf(0,cast_flash-dt)
    time += dt
    if energy>=5 and owned.is_empty() and message.begins_with("Накопи"):tell("Нажми E для захвата")
    notice -= dt
    immune -= dt
    shield=maxf(0,shield-dt)
    for i in 3:skill_timers[i]=maxf(0,skill_timers[i]-dt)
    var prev=player
    player = (player + move.limit_length()*dt*157*lerpf(base_stride,stride,forest)).clamp(FIELD.position,FIELD.end)
    if sector()==LAIR and not boss:
        if prev.x<GATE.x:player.x=GATE.x-1
        else:player.y=GATE.y-1
        if notice<=0:tell("Логово закрыто • нужно %d зон"%(COUNT-1))
    refresh_forest()
    walking=prev.distance_to(player)>0.01
    travel+=prev.distance_to(player)
    engaged=boss
    if engaged:
        reinforce-=dt
        if reinforce<=0:reinforcements()
    if region>0 or not missiles.is_empty() or not danger.is_empty():
        hazards(dt)
        if state=="loss":return
    if not practice and not boss and time>=next_guard:send_guard()
    spawn -= dt
    if spawn<=0 and not boss:
        wave()
        spawn = (4.0 if practice else maxf(3.0,5.0-region)*rate("wave"))
    distant_clock+=dt
    distant_tick=distant_clock>=0.2
    if distant_tick:distant_clock-=0.2
    if trees.size()>=10:index_foes()
    else:mob_bins.clear()
    buff=healing_cells.has(sector())
    for t in trees:
        t.cd -= dt
        t.hit -= dt
        if t.network==3 and t.hp<t.maxhp and t.hit<=-3:
            t.mend+=dt
            if t.mend>=3:
                t.mend=0
                t.hp=minf(t.maxhp,t.hp+1)
        if t.cd<=0 and (distant_tick or t.pos.distance_squared_to(player)<640000):
            var first=fire(t.pos,260 if t.level==3 else 216 if t.level==2 else 192,(2+bark*forest)*tree_multiplier(t),hero==3,null,t)
            if t.level==3:fire(t.pos,260,(2+bark*forest)*tree_multiplier(t),hero==3,first,t)
            t.cd = maxf(t.cd,-0.2)+(0.84 if t.network==3 else 1.05)
    if buff and time-last_damage>=4 and hp<max_hp:
        regen+=dt*local_healing()
        if regen>=1:
            hp=minf(max_hp,hp+1)
            regen-=1
    else:regen=0.0
    shot -= dt
    if shot<=0:
        fire(player,AUTO_RANGE,lerpf(base_power,power,forest)/5.0+int(healing_cells.get(sector(),0)==3))
        shot = 0.39/(1.0+(fire_speed+haste(energy))*0.01)
    for i in range(sparks.size()-1,-1,-1):
        var spark=sparks[i]
        spark.age+=dt
        if spark.age<0.25:continue
        spark.pos=spark.pos.move_toward(player,dt*maxf(520,spark.pos.distance_to(player)*6))
        if spark.pos.distance_to(player)<9:sparks.remove_at(i)
    for i in range(bolts.size()-1,-1,-1):
        var b = bolts[i]
        if b.target.hp<=0 or time>=b.impact:
            if b.target.hp>0:
                if b.tower==null:deal(b.target,1 if b.target.armor else b.power)
                else:tower_hit(b.target,1 if b.target.armor else b.power)
                b.target.hit = 0.1
                if b.tower!=null:
                    if b.target.lure==null or b.target.lure.hp<=0:b.target.threat=0
                    b.target.lure=b.tower
                    b.target.threat+=1
                elif not b.target.siege and b.target.kind!=3 and b.target.hold<=0:
                    b.target.hunting=true
                if b.splash:
                    effects.append({pos=b.target.pos,ttl=0.38,radius=65})
                    for other in foes:
                        if b.tower!=null and b.tower.level<(3 if other.siege else 2 if other.reach else 1):continue
                        if other!=b.target and other.pos.distance_to(b.target.pos)<65:
                            tower_hit(other,(1+bark*forest)*(tree_multiplier(b.tower) if b.tower!=null else 1.0))
            bolts.remove_at(i)
    for i in range(effects.size()-1,-1,-1):
        effects[i].ttl -= dt
        if effects[i].ttl<=0: effects.remove_at(i)
    # Resolve a killing blow before an attacker can reclaim a sector in the same tick.
    if boss:
        for lord in foes:
            if lord.kind==3 and lord.hp<=0:
                kills+=1
                energy+=REWARD[3]
                foes.erase(lord)
                owned[LAIR]=true
                state="win"
                return
    for i in range(foes.size()-1,-1,-1):
        var e = foes[i]
        if e.hp<=0:
            kills += 1
            var bounty=12 if e.elite else REWARD[e.kind]
            if e.elite:
                slain+=1
                guard_bonus+=1
                for unit in foes:
                    if unit.hp<=0:continue
                    if unit.kind==3:continue
                    var gain=0.01
                    var ratio=(unit.factor+gain)/unit.factor
                    unit.factor+=gain
                    unit.hp*=ratio
                    unit.max_hp*=ratio
                tell("Воевода пал • войска +%d%%"%guard_bonus)
            energy+=bounty
            if e.pos.distance_squared_to(player)<340000 and sparks.size()<14:sparks.append({pos=e.pos,origin=e.pos,age=0.0,value=bounty})
            foes.remove_at(i)
            continue
        if e.kind==3 and not engaged:
            if e.pos!=THRONE:
                e.left=e.pos.x>THRONE.x
                e.travel+=dt*215*e.factor
                e.pos=e.pos.move_toward(THRONE,dt*215*e.factor)
            else:
                recovery+=dt
                if recovery>=1:
                    recovery-=1
                    e.hp=minf(e.max_hp,e.hp+4*e.factor)
            continue
        e.hit -= dt
        e.bound-=dt
        if e.bound>0:continue
        if e.kind==3 and not practice:boss_attack(e,dt)
        var target = player
        var tree = null
        if e.kind==3:
            var nearest=e.pos.distance_to(player)
            for t in trees:
                if e.pos.distance_to(t.pos)<nearest:
                    nearest=e.pos.distance_to(t.pos)
                    tree=t
                    target=t.pos
        else:
            e.hold-=dt
            if e.hold>0 and e.focus!=null and e.focus.hp>0:
                tree=e.focus
            elif e.hunting:
                tree=quarry(e)
                e.seen=-1
            else:
                if e.seen!=revision or (time>=e.scan and (distant_tick or e.pos.distance_squared_to(player)<640000)):
                    e.nearest_tree=quarry(e)
                    e.scan=time+0.15+0.01*(i%7)
                    e.seen=revision
                tree=e.nearest_tree
                if not e.siege and tree!=null and e.pos.distance_squared_to(player)<=e.pos.distance_squared_to(tree.pos):
                    tree=null
                    e.hunting=true
            if tree!=null:target=tree.pos
        if e.reach>0:
            var mage=e.tier in [5,9]
            e.throw_cd-=dt
            if e.aim>0:
                e.aim-=dt
                if e.aim<=0:
                    var damage=5 if e.siege else (25 if mage else 12)+(4 if e.tier>=7 else 0)
                    launch(e.pos,e.lock,0,290 if mage else 360,damage*e.factor,3)
                continue
            if e.pos.distance_to(target)<=e.reach:
                if e.throw_cd<=0:
                    e.throw_cd=2.8 if e.siege or mage else 2.1
                    if tree!=null:
                        tree.hp-=(5 if e.siege else 2 if mage else 1)*e.factor*rate("damage")
                        tree.hit=0.4
                        if tree.hp<=0:break_tree(tree)
                    else:
                        e.aim=0.6 if mage else 0.32
                        e.lock=player+(player-prev)/maxf(dt,0.001)*0.35
                continue
        if e.reach==0 and (e.kind==2 or e.elite) and tree==null:
            e.throw_cd-=dt
            if e.aim>0:
                e.aim-=dt
                if e.aim<=0:launch(e.pos,e.lock,0,172,14*e.factor,3)
                continue
            if e.throw_cd<=0 and e.pos.distance_to(player)>90 and e.pos.distance_to(player)<259:
                e.aim=0.84
                e.lock=player
                e.throw_cd=2.7 if e.elite else 5.5
                continue
        if (e.kind==5 and tree==null) or e.rush>0:
            e.rest-=dt
            if e.rush>0:
                e.rush-=dt
                if e.rush<0.32:
                    e.travel+=dt*190
                    e.left=e.lock.x<e.pos.x
                    e.pos=e.pos.move_toward(e.lock,dt*550*(e.factor if e.kind==3 else 1.0))
                    if e.pos.distance_to(player)<27:
                        hurt((8 if e.physical else DAMAGE[e.kind]+(8 if e.elite else 0))*e.factor,"Воевода" if e.elite else ["Тень","Нетопырь","Громила",LORDS[region],"Щитоносец","Волк"][e.kind])
                        if state=="loss":return
                continue
            if e.rest<=0 and e.pos.distance_to(player)<154:
                e.rush=0.94
                e.lock=player
                e.rest=3.2
                continue
        if e.pos.distance_to(target)>(42 if e.kind==3 else 23):
            var slow=slowed(e.pos)
            var speed=e.speed
            if time<8 and e.pos.distance_to(target)>490:speed=280
            if e.siege:speed*=0.8
            elif e.physical or e.tier==1:speed*=0.9
            if e.kind==3:
                speed=75 if practice else (205 if e.pos.distance_to(player)>197 else e.speed)*e.factor
                slow=false
            if absf(target.x-e.pos.x)>1:e.left=target.x<e.pos.x
            e.travel+=dt*speed*(0.45 if slow else 1.0)
            e.pos = e.pos.move_toward(target,dt*speed*(0.45 if slow else 1.0))
        elif tree != null:
            if tree.hit<=0:
                tree.hp -= 1 if practice else rate("damage")*e.factor*(4 if e.kind==3 or e.tier==8 else 3 if e.elite else (2 if e.kind==2 else 1))
                tree.hit = 0.8
                if tree.hp<=0:break_tree(tree)
        else:
            hurt((8 if e.physical else DAMAGE[e.kind]+(8 if e.elite else 0))*e.factor,e.variant if e.variant!="" else "Воевода" if e.elite else ["Тень","Нетопырь","Громила",LORDS[region],"Щитоносец","Волк"][e.kind])
            if state=="loss":return
    if practice and boss and energy<3:energy=3
    offer_gift()

func offer_gift():
    if gifts<slain:
        choices=[[0,1,2],[3,4,5],[1,2,4],[0,3,5]][gifts%4].duplicate()
        if stride>=1.6 and 3 in choices:choices[choices.find(3)]=2
        if cooldown<=0.4 and 4 in choices:choices[choices.find(4)]=0 if 0 not in choices else 1
        gifts+=1
        state="gift"
