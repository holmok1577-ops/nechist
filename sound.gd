extends Node

const RATE=22050
const NOTES={
    "click":[440,660],"plant":[294,440,587],"hit":[123,73],
    "spell":[523,392,784],"spark":[988],"gift":[392,494,587,784],
    "win":[294,370,440,587,740,880],"loss":[330,294,247,147],
    "boss":[98,82,98,73],"shot":[233]
}
var bank={}
var channels=[]
var volume=3
var music=2
var index=0
var beat=0.0
var step=0
var battle=false
const MELODY=[62,69,72,74,0,69,65,64,62,0,57,60,62,65,64,60,
    58,65,69,72,70,0,65,62,60,67,64,69,67,64,60,0]
const BASS=[38,38,34,36,38,41,36,33]

func _ready():
    for i in 12:
        var player=AudioStreamPlayer.new()
        add_child(player)
        channels.append(player)
    for n in NOTES:
        bank[n]=pluck(NOTES[n],0.12 if n in ["win","loss","boss","gift"] else 0.059)
    for n in MELODY+BASS:
        if n>0 and not bank.has(n):
            bank[n]=pluck([440.0*pow(2.0,(n-69)/12.0)],0.76 if n<50 else 0.36)

func pluck(notes,duration):
    var stream=AudioStreamWAV.new()
    stream.format=AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate=RATE
    var length=int(RATE*duration)
    var bytes=PackedByteArray()
    bytes.resize(length*notes.size()*2)
    for j in notes.size():
        for i in length:
            var phase=TAU*notes[j]*i/RATE
            var env=minf(1,i/75.0)*pow(1.0-float(i)/length,3.0)
            var sample=sin(phase)+0.34*sin(phase*2.004)+0.16*sin(phase*3.001)
            bytes.encode_s16(2*(j*length+i),int(sample*env*14000))
    stream.data=bytes
    return stream

func play(key):
    if volume<=0:return
    index=(index+1)%8
    var p=channels[index]
    p.stream=bank[key]
    p.volume_db=volume*4-22-(12 if key in ["spark","shot"] else 0)
    p.play()

func _process(delta):
    beat-=delta
    if beat>0:return
    beat=0.27 if battle else 0.39
    if music>0:
        var melody=MELODY[step%32]
        if melody and (battle or step%2==0):note(8+step%2,melody)
        if step%4==0:note(10,BASS[floori(step/4.0)%8])
    step=(step+1)%64

func note(channel,n):
    var p=channels[channel]
    p.stream=bank[n]
    p.volume_db=music*4-29
    p.play()
