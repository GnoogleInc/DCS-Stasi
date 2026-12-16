"""Exercise the read-only native airbase map exporter against DCS API fixtures."""
from pathlib import Path
import sys

from lupa import lua51

ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'src'/'mission'/'campaign'/'visibility.lua'


def main():
    source=SOURCE.read_text(encoding='utf-8')
    start=source.index('-- Read-only native airfield geometry')
    end=source.index('function A.initVisibility()',start)
    snippet=source[start:end]
    lua=lua51.LuaRuntime(encoding=None)
    lua.execute(b"""
        Anti={}
        local stands={}
        for i=1,130 do
            stands[i]={vTerminalPos={x=i,y=-i},Term_Index=i,Term_Type=68}
        end
        local base={}
        function base:isExist() return true end
        function base:getPoint() return {x=100,z=200} end
        function base:getDesc() return {category=0} end
        function base:getName() return 'Rayak' end
        function base:getID() return 42 end
        function base:getCoalition() return 2 end
        function base:getRunways()
            return {
                {position={x=100,z=200},course=1.2,length=2500,width=45},
                {position={x=0,z=0},course=0,length=-1,width=20}
            }
        end
        function base:getParking(_) return stands end
        local broken={isExist=function() error('stale DCS object') end}
        world={getAirbases=function() return {broken,base} end}
    """)
    lua.execute(snippet.encode('utf-8'))
    rows=lua.eval(b'Anti.exportAirbaseMap()')
    assert len(rows)==1
    row=rows[1]
    assert row[b'name']==b'Rayak' and row[b'id']==42 and row[b'side']==2
    assert row[b'x']==100 and row[b'z']==200
    assert len(row[b'runways'])==1
    runway=row[b'runways'][1]
    assert runway[b'length']==2500 and runway[b'width']==45
    assert len(row[b'parking'])==128
    assert row[b'parking'][1][b'z']==-1
    print('Native DCS airbase map exporter: valid runways, Vec2 parking and bounds passed.')


if __name__=='__main__':
    main()
