"""Bounded DCS map telemetry and a dependency-free, host-rendered relief map."""
import native_campaign as native
import re
import struct
import threading
import time
import zlib

import release

PREFIX = re.escape(release.prefix())
TERRAIN = re.compile(PREFIX + rb'terrain ([a-f0-9]{32}) (\d{1,3}) ([A-Za-z0-9_-]{224})\r?$')
ALPHABET = b'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_'
TRACK = re.compile(PREFIX + rb'red path ([a-f0-9]{32}) (\d{1,10}) (\d{1,12}) (\d{1,3}) ([-0-9:,]{1,3500})\r?$')
JOBS = re.compile(PREFIX + rb'blue journeys ([a-f0-9]{32}) (\d{1,10}) ([a-z0-9:,|-]{1,512})\r?$')
JOB = re.compile(rb'(\d{1,6}):(air|ground):(pending|moving|missing|landing|deployed):(-?\d{1,7}):(-?\d{1,7})')


def tracks(session, flights, lines):
    if not session or not flights:
        return
    for line in reversed(native.select(lines,b'red path')):
        if b'red path ' not in line:
            continue
        m = TRACK.search(line)
        if not m or m[1].decode() != session:
            continue
        row = flights.get(m[3].decode())
        if not row or 'path' in row or row['seconds'] != int(m[2]):
            continue
        try:
            if native.lib:
                points = native.route(m[5])
            else:
                points = []
                for raw in m[5].split(b','):
                    if len(points) >= 129 or len(raw)>32:
                        raise ValueError
                    x,z,y,speed = map(int,raw.split(b':'))
                    if max(abs(x),abs(z))>1000000 or not -1000<=y<=50000 or not 0<=speed<=1500:
                        raise ValueError
                    points.append(dict(x=x,z=z,y=y,speed=speed))
            if 2<=len(points) and int(m[4])<len(points):
                row.update(position=points[0],path=points[1:],workIndex=int(m[4]))
        except ValueError:
            continue


def journeys(session, elapsed, lines):
    if not session or not isinstance(elapsed,(float,int)):
        return []
    for line in reversed(native.select(lines,b'blue journeys')):
        if b'blue journeys ' not in line:
            continue
        m = JOBS.search(line)
        if not m or m[1].decode()!=session:
            continue
        if not -5<=elapsed-int(m[2])<=18 or m[3]==b'none':
            return []
        if native.lib:
            return native.journeys(m[3])
        result=[]
        for raw in m[3].split(b'|'):
            job=JOB.fullmatch(raw)
            if not job or len(result)>=4 or max(abs(int(job[4])),abs(int(job[5])))>1000000:
                return []
            result.append(dict(site=int(job[1]),mode=job[2].decode(),phase=job[3].decode(),x=int(job[4]),z=int(job[5])))
        return result
    return []


def relief(rows):
    def chunk(name,data):
        return struct.pack('>I',len(data))+name+data+struct.pack('>I',zlib.crc32(name+data))
    pixels=native.pixels(rows,native.lib) if native.lib else _pixels(rows)
    return (b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',224,224,8,6,0,0,0))+
            chunk(b'IDAT',zlib.compress(pixels,3))+chunk(b'IEND',b''))


def _pixels(rows):
    pixels=bytearray()
    above=None
    for i in range(224):
        row=rows.get(i)
        pixels.append(0)
        if row is None:
            pixels.extend(bytes(224*4))
        else:
            for j,h in enumerate(row):
                if h==0:
                    pixels.extend((14,43,62,255))
                else:
                    slope=(row[max(0,j-1)]-h)+(above[j]-h if above else 0)
                    shade=max(-17,min(22,slope*2))
                    pixels.extend((39+h+shade,61+h//2+shade,57+h//2+shade,255))
        above=row
    return pixels


class Terrain:
    def __init__(self):
        self.rows={}
        self.png=None
        self.version=0
        self.next_update=0

    def collect(self,session,lines):
        if self.version==224 or time.monotonic()<self.next_update:
            return self.version
        self.next_update=time.monotonic()+5
        for line in native.select(lines,b'terrain'):
            if b'terrain ' not in line:
                continue
            m=TERRAIN.search(line)
            if m and m[1].decode()==session and int(m[2])<224 and int(m[2]) not in self.rows:
                self.rows[int(m[2])]=native.terrain_row(m[3]) if native.lib else [ALPHABET.index(c) for c in m[3]]
        if len(self.rows)!=self.version:
            self.png=relief(self.rows)
            self.version=len(self.rows)
        return self.version


class Snapshot:
    """Coalesce simultaneous app and LAN polls. Never cache a command."""
    def __init__(self):
        self.lock=threading.Lock()
        self.until=0
        self.value=None

    def read(self,build):
        with self.lock:
            if time.monotonic()>=self.until:
                self.value=build()
                self.until=time.monotonic()+0.85
            return self.value

    def invalidate(self):
        with self.lock:
            self.until=0
