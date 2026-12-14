"""Offline fixture for arrival livery discovery and safe Lua serialization."""
import sys
import tempfile
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import liveries07

class Liveries(unittest.TestCase):
    def test_stock_preferred_and_fighter_custom_fallback(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            def skin(path,label):
                p=root/path
                p.mkdir(parents=True)
                (p/'description.lua').write_text('name = "'+label+'"\nerror("never execute")')
            skin('DCS/Bazar/Liveries/c-130/Stock Freight','Civilian cargo')
            skin('DCS/Bazar/Liveries/c-130/Air Force','Military Air Cargo')
            skin('DCS/Bazar/Liveries/c-130/Plain','Normal paint')
            skin('DCS/CoreMods/aircraft/Hercules/Liveries/C-130J-30/Safair','Safair')
            skin('Saved/Liveries/C-130/Local Civilian','Civilian')
            skin('Saved/Liveries/F-16C_50/Private Demo','Civilian demonstrator')
            skin('Saved/Liveries/F-16C_50/Bad;Civilian','Civilian')
            actual=liveries07.discover(root/'DCS',root/'Saved')
            self.assertEqual(actual,{'c-130':['Stock Freight'],'c-130j-30':['Safair'],'f-16c_50':['Private Demo']})
            self.assertEqual(liveries07.lua_table(actual),
                '{["c-130"]={"Stock Freight"},["c-130j-30"]={"Safair"},["f-16c_50"]={"Private Demo"}}')
            self.assertEqual(liveries07.discover(root/'missing',root/'missing'),{})
            with self.assertRaises(ValueError):
                liveries07.lua_table({'c-130':['x"; error()']})

if __name__=='__main__':
    unittest.main()
