"""Treasury regressions using the real checkpoint reader and temporary save directory."""
import sys,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
import economy05,market03,release
from manage04 import CONFIG
from campaign04 import Campaign,atomic,encode,read,checksum
from inventory05 import counts
from debug_bridge import DebugBridge

class Reader:
    def __init__(self,path): self.path=path
    def snapshot(self): return {'release':release.CURRENT,'status':'recent','elapsed':600}

class Economy(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory();self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name);log=self.root/'Logs'/'dcs.log';log.parent.mkdir()
        self.b=DebugBridge(Reader(log),CONFIG['aircraft_prices'])
        self.c=self.b.campaign=Campaign(self.b)
        self.c.begin('a'*32)
        self.c.line((f'[STASI-{release.CURRENT}] restored {self.c.session} seconds=0').encode())
        log.write_text(f'[STASI-{release.CURRENT}] debug ready session={self.c.session}\n')
        self.b.status()
        self.assertTrue(self.b.status()['enabled'])
    def cut(self,seconds,states=None):
        raw='a:Su-25T;'+('|'.join(k+':'+v for k,v in (states or {}).items()))+';;;;'+counts({'aim120':16,'aim9x':16,'gbu12':12,'mk82':24})
        self.c.commit(seconds,raw)
        return self.c.load()
    def test_enemy_policy_and_checkpoint_rehost(self):
        import enemy06
        settings=enemy06.default_settings()
        settings['buyInterval']=60
        self.c.set_enemy_settings(settings,self.c.session)
        d=self.cut(60)
        self.assertEqual(len(d['enemy']['airframes']),1)
        self.assertEqual(d['enemy']['airframes'][0]['model'],'Mi-8MT')
        self.assertEqual(d['enemy']['cash'],CONFIG['starting_cash']-CONFIG['aircraft_prices']['Mi-8MT'])
        self.c.begin('b'*32)
        self.assertEqual(self.c.enemy_settings,settings)
        self.assertEqual(self.c.enemy,d['enemy'])
        self.assertEqual(self.cut(60)['enemy'],d['enemy'])

    def test_income_and_rehost(self):
        rate=CONFIG['territory_rate'];opening=CONFIG['starting_cash']
        d=self.cut(599);self.assertEqual(d['economy']['cash'],opening)
        self.c.begin('b'*32)
        self.assertIn(';599:0;',self.c.packet.read_text())
        d=self.cut(600);self.assertEqual(d['economy']['cash'],opening+rate)
        d=self.cut(600);self.assertEqual(d['economy']['cash'],opening+rate)
        d=self.cut(1200);self.assertEqual(d['economy']['cash'],opening+2*rate)
        self.assertEqual(d['economy']['carry'],0)
    def test_reserve_reject_then_bankrupt(self):
        # These actual catalogue prices total the opening balance exactly.
        models=['C-130J-30','A-10A','A-10A']
        ids=[str(i)*32 for i in range(1,4)]
        self.assertEqual(sum(CONFIG['aircraft_prices'][m] for m in models),CONFIG['starting_cash'])
        for i,(model,key) in enumerate(zip(models,ids)):
            market03.prepare(self.b,CONFIG,dict(revision=i,kind=model,basket={}),key)
        total=market03.summary(self.b,CONFIG)
        self.assertEqual(total['cash'],CONFIG['starting_cash']);self.assertEqual(total['availableCash'],0)
        self.assertFalse(total['defeated'])
        d=self.cut(10,{k:'restart' for k in ids});self.assertFalse(d['economy']['defeated'])
        d=self.cut(12,{ids[0]:'rejected',ids[1]:'complete',ids[2]:'complete'})
        self.b.status();total=market03.summary(self.b,CONFIG)
        self.assertEqual(total['cash'],120000);self.assertEqual(total['reserved'],0)
        self.assertFalse(total['defeated'])
        key='d'*32;market03.prepare(self.b,CONFIG,dict(revision=3,kind=models[0],basket={}),key)
        d=self.cut(14,{key:'restart'});self.assertEqual(d['economy']['cash'],120000)
        d=self.cut(16,{key:'complete'});self.assertEqual(d['economy']['cash'],0)
        self.assertTrue(d['economy']['defeated']);self.assertTrue(self.c.defeat_file.is_file())
        self.assertEqual(self.c.defeat_file.read_text(),self.c.session+'|16')
        self.assertFalse(self.b.status()['enabled'])
        with self.assertRaises(RuntimeError): self.b.submit(dict(action='add',kind='Su-25T',quantity=1),self.c.session)
        with self.assertRaises(RuntimeError): market03.prepare(self.b,CONFIG,dict(revision=4,kind='Su-25T',basket={}), 'e'*32)
        self.assertEqual(self.cut(3600),d) # Terminal save cannot accrue or be overwritten.
        self.c.begin('c'*32)
        self.assertIn(';16:1;',self.c.packet.read_text())
        self.assertTrue(self.c.economy['defeated'])
    def test_guaranteed_cargo_and_policy(self):
        cost=CONFIG['catalog']['mk82']['price'];key='d'*32
        market03.prepare(self.b,CONFIG,dict(revision=0,kind='C-130',basket={'mk82':1}),key)
        d=self.cut(8,{key:'applied'});self.assertEqual(d['economy']['cash'],CONFIG['starting_cash']-cost)
        d=self.cut(10,{key:'complete'});self.assertEqual(d['economy']['cash'],CONFIG['starting_cash']-cost)
        self.assertEqual(economy05.site_policy(('airbase','oil','factory','factory'),5000),{'rate':25000,'factory_discount':10})
        old={'seconds':7200,'orders':[]}
        self.assertEqual(economy05.initial(old,CONFIG)['earned'],0)
        with self.assertRaises(ValueError): economy05.validate(dict(d['economy'],cash=-1),d['orders'],CONFIG)

if __name__=='__main__':unittest.main(verbosity=2)
