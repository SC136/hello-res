"""Render the three original, self-contained Hello Res listening demos.

Run with Python 3.10+, numpy, scipy, and ffmpeg (libmp3lame) on PATH.
All instruments, impulse responses, and percussion are synthesized here.
"""

from functools import lru_cache
from math import cos, pi, sin
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal


OUTPUT = Path(__file__).resolve().parents[2] / 'assets' / 'audio'
SR = 44100
TAU = 2 * pi


def clock(length):
    return np.arange(round(SR * length)) / SR


def filter_audio(x, hz, kind='lowpass'):
    return signal.sosfilt(signal.butter(2, hz, kind, fs=SR, output='sos'), x, axis=0)


def onset(t, attack):
    return 1 - np.exp(-t / attack)


@lru_cache(maxsize=192)
def instrument(name, note):
    """Return a mono sustained voice. The sequencer applies note-off times."""
    seconds = {'pad': 5, 'bass': 2.8, 'bell': 3.2, 'pluck': 2.25,
               'keys': 3.8, 'felt': 4.5, 'pulse': 2, 'reed': 3}[name]
    t = clock(seconds)
    f = 440 * 2 ** ((note - 69) / 12)
    p = TAU * f * t
    rng = np.random.default_rng(123 + note)
    if name == 'pad':
        # Bowed ensemble with independent pitch drift across the section.
        x = np.zeros_like(t)
        for cents in [-8, -2, 5, 10]:
            q = p * (1 + cents / 1731) + rng.uniform(0, TAU)
            q += .13 * np.sin(TAU * rng.uniform(3.5, 5) * t)
            x += np.sin(q) + .29 * np.sin(2*q) + .14 * np.sin(3*q)
        x = .41 * x * onset(t, .28) * (.85 + .15*np.sin(8*t))
    elif name == 'bass':
        q = p + .33 * onset(t, .022)
        x = np.sin(q) + .42*np.sin(2*q)*np.exp(-1.2*t)
        x += .19*np.sin(3*q)*np.exp(-4*t) + .07*np.sin(5*q)*np.exp(-11*t)
        x = np.tanh(1.35*x) * onset(t, .006) * np.exp(-.68*t)
    elif name == 'bell':
        x = np.sin(p+.09*np.sin(30*t)) + .18*np.sin(p*3.99)*np.exp(-8*t)
        x += .055*np.sin(p*8.16)*np.exp(-23*t)
        x *= onset(t, .005) * (.89 + .11 * np.cos(32*t)) * np.exp(-1.52*t)
    elif name == 'keys':
        q = p + .48 * np.sin(p*2.005) * np.exp(-5*t)
        x = np.sin(q) + .20*np.sin(p*2)*np.exp(-3*t)
        x += .22*np.sin(p*1.0022) + .08*np.sin(5.004*p)*np.exp(-9*t)
        x *= onset(t, .006) * np.exp(-.9*t) * (.94+.06*np.cos(23*t))
    elif name == 'reed':
        q = p + .14*np.sin(31*t)*onset(t, .18) + .65*np.exp(-30*t)
        x = np.sin(q) + .14*np.sin(2*q) + .12*np.sin(3*q)
        x += .08*filter_audio(rng.normal(size=len(t)), [950, 3800], 'bandpass')
        x *= onset(t, .036) * np.exp(-.5*t)
    elif name == 'pulse':
        x = .68*np.sin(p) + .42*np.sin(1.005*p)
        x += np.exp(-5*t)*(.31*np.sin(2*p) + .2*np.sin(3*p) + .1*np.sin(5*p))
        x *= onset(t, .009) * np.exp(-2.45*t)
    else:
        # Subtle string stiffness and unison beating. Faster decay for overtones.
        guitar = name == 'pluck'
        x = np.zeros_like(t)
        for h, amp in enumerate([1, .46, .18, .15, .05, .06, .04, .02], 1):
            q = p*h*(1 + .00007*h*h)
            harmonic = .71*np.sin(q) + .29*np.sin(q*1.0018)
            x += amp * harmonic * np.exp(-t * (.72 + h**1.28 * (.72 if guitar else .34)))
        noise = filter_audio(rng.normal(size=len(t)), 3100 if guitar else 1400)
        x += noise * .32 * np.exp(-t*64)
        x *= onset(t, .002 if guitar else .007)
    return x.astype('float32')


def percussion(name, rng):
    t = clock(.73)
    noise = rng.normal(size=len(t))
    if name in ('kick', 'thump'):
        pitch = 45 if name == 'kick' else 54
        tone = np.sin(TAU*(pitch*t + 1.9*onset(t, .019)))
        x = np.tanh(1.45*tone) * np.exp(-t*(8 if name == 'kick' else 12))
        x += filter_audio(noise, 3100)*.3*np.exp(-t*180)
    elif name in ('snare', 'brush'):
        x = .57*np.sin(TAU*(177*t + .48*onset(t, .018))) * np.exp(-23*t)
        x += .91*filter_audio(noise, [650, 8100], 'bandpass')*np.exp(-17*t)
        if name == 'brush':
            x = filter_audio(x, 4200)
    elif name == 'clap':
        x = np.zeros_like(t)
        for start in [0, .009, .021, .032]:
            x += (t >= start)*np.exp(-(t-start)*(78 if start < .03 else 14))
        x *= filter_audio(noise, [920, 6400], 'bandpass')
    elif name == 'rim':
        x = np.sin( TAU*402*t) + .54*np.sin(TAU*1224*t) + .35*noise
        x *= np.exp(-t*45)
    else:
        x = filter_audio(noise, [5600, 13500], 'bandpass')
        x *= np.exp(-t*{'hat':72, 'open':13, 'sand':29}[name])
        if name == 'sand':
            x *= onset(t, .013)
    return (x*onset(t, .001)).astype('float32')


class Song:
    def __init__(self, bpm, beats, seed):
        self.beat = 60 / bpm
        self.rng = np.random.default_rng(seed)
        shape = (round(SR*(beats*self.beat + 2.6)), 2)
        self.dry = np.zeros(shape, 'float32')
        self.send = np.zeros(shape, 'float32')
        self.echo = np.zeros(shape, 'float32')

    def add(self, beat, wave, level, pan, space, delay=0):
        start = round((.07 + self.beat * beat)*SR)
        n = min(len(wave), len(self.dry)-start)
        section = slice(start, start+n)
        angle = pi/4 * (1+pan)
        for channel, gain in enumerate([cos(angle), sin(angle)]):
            body = wave[:n] * (level * gain)
            self.dry[section,channel] += body
            if space:
                self.send[section,channel] += body * space
            if delay:
                self.echo[section,channel] += body * delay

    def note(self, beat, name, pitch, length, level, pan=0, space=.18, delay=0):
        release = {'pad': .85, 'bass': .046, 'pulse': .19, 'pluck': .24}.get(name,.38)
        source = instrument(name,pitch)
        n = min(len(source), round(SR*(self.beat*length+release)))
        wave = source[:n].copy()
        tail = min(n, round(release*SR))
        wave[-tail:] *= np.cos(np.linspace(0, pi/2, tail))**2
        self.add(beat,wave,level,pan,space,delay)

    def chord(self, beat, name, notes, length, level, space=.23):
        for i,pitch in enumerate(notes):
            self.note(beat+.013*i, name, pitch, length, level*self.rng.uniform(.89,1.0),
                      [-.38,.33,-.14,.46,-.48][i],space)

    def hit(self, beat, name, level, pan=0):
        body = name in ('kick', 'thump')
        wave = percussion(name, self.rng)
        wobble = 0 if body else self.rng.uniform(-.009,.01)
        self.add(beat+wobble,wave,level*self.rng.uniform(.91,1),pan,.014 if body else .16)

    def finish(self, filename, title, room, delay_beats):
        delay = round(SR*self.beat*delay_beats)
        repeat = filter_audio(self.echo, 4100).astype('float32')
        for count in range(1,5):
            pos = count*delay
            repeat = repeat[:,::-1]
            self.dry[pos:] += repeat[:-pos]
            repeat *= .46
        # A stereo room with a reflected, progressively darkening tail.
        t = clock(room)
        for channel in (0,1):
            impulse = self.rng.normal(size=len(t))*np.exp(-t*6.8/room)
            impulse *= onset(t,.036)
            impulse = filter_audio(impulse,[210,6500],'bandpass')
            impulse /= np.linalg.norm(impulse)
            impulse[:round(SR*.019)] = 0
            source = self.send[:,channel] + .32*self.send[:,1-channel]
            self.dry[:,channel] += signal.oaconvolve(source,impulse)[:len(source)]
        out = filter_audio(self.dry, 29, 'highpass')
        out = np.tanh(.83*out/np.percentile(np.abs(out[SR:-SR]), 99.7))
        out *= .82 / np.max(np.abs(out))
        out[-2*SR:] *= np.cos(np.linspace(0,pi/2,2*SR))[:,None]**2
        path = OUTPUT / (filename+'.mp3')
        subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),
                        '-ac','2','-i','pipe:0','-c:a','libmp3lame','-b:a','192k',
                        '-metadata','artist=Hello Res','-metadata','album='+title,
                        '-metadata','title='+title,str(path)],
                       input=out.astype('<f4').tobytes(),check=True)
        print(title, round(len(out)/SR,2), 'seconds', flush=True)


def dusk():
    song = Song(82,68,922)
    changes = [
        (40,[55,59,62,66]), (33,[55,59,61,66]), (38,[54,57,61,64]),
        (35,[54,57,62,73]), (40,[55,59,62,66]), (33,[55,59,61,66]),
        (38,[54,57,61,64]), (35,[57,63,66,72]),
    ]
    phrases = [
        [(0,71,.52),(.78,74,.63),(1.58,76,.24),(2,78,1.0),(3.55,74,.32)],
        [(0,73,1.32),(1.83,71,.22),(2.31,69,.46),(3.04,66,.62)],
        [(.55,69,.32),(1.02,71,.4),(1.8,73,.14),(2,76,.71),(3.05,74,.53)],
        [(0,71,1.55),(3.02,66,.2),(3.51,69,.29)],
        [(0,71,.44),(.78,74,.58),(1.56,76,.24),(2,78,.9),(3.01,81,.53)],
        [(.03,78,.79),(1.1,76,.23),(1.58,73,.73),(2.81,71,.64)],
        [(0,69,.75),(1.09,66,.23),(1.57,64,.82),(2.99,66,.68)],
        [(.59,66,.36),(1,69,.67),(2.05,72,.51),(3.04,75,.64)]
    ]
    for bar in range(16):
        j = bar % 8
        root,voicing = changes[j]
        b = bar*4
        song.chord(b,'keys',voicing,1.56,.132)
        song.chord(b+2.57,'keys',voicing, .56 if bar%2 else 1.04,.089)
        for step, delta, length in [(0,0,1.15),(1.57,7,.28),(2.04,12,.22),(2.56,0,.75)]:
            song.note(b+step,'bass',root+delta,length,.39,0,.028)
        if bar%2 and bar!=15:
            song.note(b+3.58,'bass',changes[(j+1)%8][0]-1,.32,.28,0,.05)
        if bar>1 and bar!=8:
            song.chord(b-.1,'pad',voicing[:-1],3.55,.052,.39)
        if bar not in [8,9,15]:
            for beat,pitch,length in phrases[j]:
                name = 'bell' if bar<8 else 'reed'
                song.note(b+beat,name,pitch,length,.148 if name=='bell' else .121,
                          .08,.32,.206)
        if bar in [3,7,8,9,15]:
            for k,pitch in enumerate(voicing+[voicing[1]+12]):
                song.note(b+.27+k*.51,'pluck',pitch+12,.79,.119,-.29,.19,.18)
        for k in range(8):
            song.hit(b+.5*k+(.061 if k%2 else 0),'open' if k==7 and bar%2 else 'hat',
                     .067 if k%2 else .104, .28)
        if bar!=8:
            for when in ([0,1.56,2.51] if bar%2 else [0,.8,2.02,2.81]):
                song.hit(b+when,'thump',.56 if when==0 else .39)
            for when in [1.024,3.02]:
                song.hit(b+when,'brush',.315,-.08)
                song.hit(b+when+.02,'rim',.106,.14)
        if bar%4==3:
            song.hit(b+3.58,'brush',.13,-.14)
            song.hit(b+3.79,'brush',.09,.16)
    song.note(64,'bass',40,2,.34)
    song.chord(64,'keys',changes[0][1],3,.13)
    song.note(64.03,'bell',76,2.6,.17,-.08,.36,.22)
    song.hit(64,'thump',.56)
    song.finish('dusk','Dusk',1.87,.75)


def tide():
    # Slow six-eight. Each beat here is an eighth note.
    song = Song(177,150,331)
    changes = [
        (38,[57,62,66,69,76]),(37,[57,61,64,69,71]),(35,[54,59,62,66,69]),
        (43,[55,59,62,66,69]),(38,[54,57,62,66,69]),(40,[55,59,62,64,71]),
        (43,[55,59,62,69,71]),(33,[52,57,61,64,71])
    ]
    melody = [
        [(0,78,3.6),(4,76,1),(5,74,.8)],[(0,73,3.62),(4,69,1.49)],
        [(0,71,1.6),(2,74,.96),(3,78,2.9)],[(.1,76,2.6),(3,74,2.28)],
        [(0,69,2.7),(3,74,.83),(4,76,.86),(5,78,.94)],
        [(0,79,3.5),(4,78,1.43)],[(0,76,1.92),(2,74,2.73)],
        [(0,73,3.81),(5,71,.84)],
    ]
    for bar in range(24):
        b = 6*bar
        root,notes = changes[bar%8]
        song.note(b,'felt',root+12,5.51,.255,-.12,.41)
        order = [0,1,2,4,3,2] if bar%2==0 else [0,2,3,4,2,1]
        for i,index in enumerate(order):
            song.note(b+i+song.rng.uniform(0,.052),'pluck',notes[index],3.3,
                      [.204,.109,.134,.14,.102,.098][i],-.42 if i%2 else .35,.33,.129)
        if bar>=3:
            song.chord(b-.11,'pad',notes[:4],5.68,.067 if bar<16 else .104,.47)
        if bar>=7:
            song.note(b,'bass',root,4.29,.235,0,.06)
        if 8<=bar<=21:
            song.hit(b,'thump',.263)
            song.hit(b+3,'rim',.082,-.27)
            for k in range(6):
                song.hit(b+k,'sand',.105 if k%3==0 else .06,.38)
        for step,pitch,duration in melody[bar%8]:
            voice = 'reed' if 8<=bar<=15 else 'felt'
            song.note(b+step+.036, voice, pitch,duration,.22 if voice=='felt' else .122,
                      .11,.4,.236)
            if 16<=bar<=22:
                song.note(b+step+.091,'felt',pitch-12,duration,.128,-.16,.29)
    song.chord(144,'felt',[50,57,64,66,74],4.9,.18,.51)
    song.note(144,'bass',38,3,.22)
    song.finish('tide','Slow Tide',3.51,2.02)


def orbit():
    song = Song(110,100,708)
    chords = [(41,[56,60,63,67]),(37,[53,56,60,63]),(32,[55,60,63,68]),(39,[55,58,63,65])]
    motif = [
        [(0,77,.61),(.79,75,.38),(1.52,72,1.16),(3.29,70,.31)],
        [(0,68,.94),(1.51,72,.34),(2.29,75,.33),(3,72,.63)],
        [(0,79,.31),(.52,80,.65),(1.55,79,.25),(2.29,75,1.33)],
        [(.02,70,.73),(1.01,72,.33),(1.54,70,.5),(2.57,67,.92)]
    ]
    for bar in range(24):
        root,chord = chords[bar%4]
        b = bar*4
        song.chord(b,'pad',chord,3.62,.077,.29)
        if bar < 12 or bar >= 16:
            for k in range(4):
                song.hit(b+k,'kick',.67)
                song.hit(b+k+.51,'open' if k%2 else 'hat',.105,.29)
                if k%2:
                    song.hit(b+k+.012,'clap',.223,-.11)
                if bar>=4:
                    song.hit(b+k+.78,'hat',.055,-.45)
                song.note(b+k+.35,'bass',root,.47,.357,0,.04)
            song.note(b+3.81,'bass',root+12,.123,.197,0,.04)
        else:
            song.note(b,'bass',root,2.44,.26)
            song.hit(b,'rim',.125,-.21)
        order = [0,2,3,1,0,1,2,3] if bar%2 else [3,2,0,1,3,1,0,2]
        for k,index in enumerate(order):
            step = b+k*.5+.03*(k%2)
            song.note(step,'pulse',chord[index]+12,.274,
                      .096 if k%2 else .077, .46 if k%2 else -.38,.19,.31)
        if bar in range(4,12) or bar in range(16,24):
            for onset_beat,pitch,length in motif[bar%4]:
                song.note(b+onset_beat,'pulse',pitch,length,.184,.04,.24,.235)
                song.note(b+onset_beat,'pulse',pitch-12,length,.145,-.12,.18)
        elif 12<=bar<16:
            song.chord(b,'keys',chord,2.97,.122,.34)
        if bar%4==3:
            song.hit(b+3.75,'clap',.104,.13)
    song.chord(96,'pulse',chords[0][1],2,.156,.38)
    song.note(96,'bass',41,1.68,.396,0,.028)
    song.hit(96,'kick',.66)
    song.finish('orbit','Orbit',2.29,.75)


if __name__ == '__main__':
    OUTPUT.mkdir(parents=True, exist_ok=True)
    dusk()
    tide()
    orbit()
