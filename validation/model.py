"""Loopback-only supervised intent classifier for synthetic EasyStep trials."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json, math, re, time, unicodedata, sys
import tongji
KEY = None

ROOT = Path(__file__).resolve().parent
SCHEMAS = ROOT.parent / 'research' / 'easystep-ai'
TRAIN = json.loads((ROOT / 'train.json').read_text())
SPEC = json.loads((SCHEMAS / 'request.schema.json').read_text())
assert set(TRAIN) == set(json.loads((SCHEMAS / 'response.schema.json').read_text())['properties']['intent']['enum'])

def features(s):
    s = re.sub(r'[^\w]', '', unicodedata.normalize('NFKC', s))
    return Counter(s[i:i+n] for n in (1,2,3) for i in range(len(s)-n+1))

docs = [(tag, features(q)) for tag, items in TRAIN.items() for q in items]
df = Counter(k for _, terms in docs for k in terms)
idf = {k: 1+math.log((1+len(docs))/(1+n)) for k, n in df.items()}

def vector(terms):
    x = {k: (1+math.log(v))*idf[k] for k,v in terms.items() if k in idf}
    norm = math.sqrt(sum(v*v for v in x.values()))
    return {k:v/norm for k,v in x.items()}

training = [(tag, vector(f)) for tag, f in docs]

def predict(q):
    query = vector(features(q))
    scores = sorted(((sum(v*x.get(k,0) for k,v in query.items()), tag)
                    for tag,x in training), reverse=True)
    votes = Counter()
    for similarity,tag in scores[:3]:
        votes[tag] += similarity ** 2
    return votes.most_common(1)[0][0] if scores[0][0] >= .26 else 'unclear'

def valid(x):
    if not isinstance(x,dict) or set(x) != set(SPEC['required']): return False
    for k,v in x.items():
        p = SPEC['properties'][k]
        if 'enum' in p and v not in p['enum']: return False
    q = x['question']
    return (type(x['muted']) is bool and type(x['level']) is int and 1<=x['level']<=3
            and isinstance(q,str) and 0<len(q)<=120 and q.strip()
            and not re.search(r'\d|@',unicodedata.normalize('NFKC',q)))

def unique(items):
    obj = dict(items)
    if len(obj)!=len(items): raise ValueError()
    return obj

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_POST(self):
        try:
            n=int(self.headers.get('Content-Length','0'))
            if not 0<n<=2048 or self.path not in ('/intent','/slow','/delay','/invalid'): raise ValueError()
            x=json.loads(self.rfile.read(n),object_pairs_hook=unique)
            if not valid(x): raise ValueError()
        except (ValueError, TypeError):
            self.send_error(400)
            return
        if KEY and self.path=='/intent':
            if x not in approved:
                self.send_error(400)
                return
            body=tongji.complete(x,KEY)
            print(dict(tongji.STATS),flush=True)
            if body is None:
                self.send_error(502)
                return
        else:
            body=json.dumps({'intent':predict(x['question'])}).encode()
        if self.path=='/invalid': body=b'{"intent":"restore","action":"open"}'
        time.sleep({'/delay':.4,'/slow':5.6}.get(self.path,0))
        try:
            self.send_response(200)
            self.send_header('Content-Type','application/json')
            self.send_header('Content-Length',str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError): pass

if __name__=='__main__':
    if '--tongji' in sys.argv:
        KEY=tongji.credential()
        approved=[r['request'] for r in json.loads((SCHEMAS/'cases.json').read_text())['intentCases']]
        print('Only /intent uses Tongji, with approved synthetic test cases.',flush=True)
    print(f'Trained on {len(docs)} phrases. Listening on 127.0.0.1:18761.',flush=True)
    ThreadingHTTPServer(('127.0.0.1',18761), Handler).serve_forever()
