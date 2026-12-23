"""Tongji Chat Completions adapter. No key in the Xcode target or console output."""
import os, json, re, subprocess, time
from pathlib import Path
import http.client
import ipaddress
import socket
from collections import Counter

ROOT = Path(__file__).resolve().parent.parent
MODEL = "DeepSeek-V4.1-Flash"
HOST = "agi.tongji.edu.cn"
PATH = "/v1/chat/completions"
PROMPT = next((ROOT/'research').glob('*第四阶段*.md')).read_text().split('### 4.3 模型系统指令 v1')[1].split('```text')[1].split('```')[0].strip()
LABELS = json.loads((ROOT/'research/easystep-ai/response.schema.json').read_text())['properties']['intent']['enum']
STATS = Counter()

WIFI = 'en0'  # Wi-Fi on this Mac
IP_BOUND_IF = getattr(socket, 'IP_BOUND_IF', 25)  # macOS <netinet/in.h>

def _wifi_socket(address, timeout, source_address=None):
    """Resolve on Wi-Fi and pin this TCP socket to Wi-Fi, even with a TUN default route."""
    if address != (HOST, 443):
        raise OSError('Unexpected Tongji endpoint')
    deadline = time.monotonic() + timeout
    def remaining():
        left = deadline - time.monotonic()
        if left <= 0:
            raise TimeoutError('Wi-Fi connection timed out')
        return left

    def output(*args):
        return subprocess.check_output(args, text=True, timeout=remaining()).strip()

    index = socket.if_nametoindex(WIFI)
    local = str(ipaddress.IPv4Address(output('/usr/sbin/ipconfig', 'getifaddr', WIFI)))
    servers = output('/usr/sbin/ipconfig', 'getoption', WIFI, 'domain_name_server')
    for server in servers.split():
        try:
            answers = output('/usr/bin/dig', '-b', local, '@'+str(ipaddress.IPv4Address(server)),
                             HOST+'.', 'A', '+short', '+time=1', '+tries=1')
        except (ValueError, subprocess.CalledProcessError):
            continue
        for answer in answers.splitlines():
            try:
                ip = ipaddress.IPv4Address(answer)
            except ValueError:  # CNAME
                continue
            if ip in ipaddress.IPv4Network('198.18.0.0/15') or ip.is_loopback or ip.is_unspecified:
                continue
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            try:
                sock.setsockopt(socket.IPPROTO_IP, IP_BOUND_IF, index)
                sock.bind((local, 0))
                sock.settimeout(min(1.5, remaining()))
                sock.connect((str(ip), 443))
                sock.settimeout(remaining())
                return sock
            except OSError:
                sock.close()
    raise OSError('No direct Tongji route via Wi-Fi')

def direct_connection():
    # Scope the dialer to this connection. HTTPSConnection keeps HOST for SNI and TLS validation.
    conn = http.client.HTTPSConnection(HOST, timeout=4.85)
    conn._create_connection = _wifi_socket
    return conn

def credential():
    name = os.environ.get('P5_KEY_NAME','TONGJI_API_KEY')
    assert re.fullmatch('[A-Za-z_][A-Za-z_0-9]*',name)
    value=os.environ.get(name)
    path=Path(os.environ.get('P5_ENV_FILE',ROOT/'.env')).expanduser()
    if not value and path.is_file():
        for line in path.read_text().splitlines():
            k,_,v=line.strip().removeprefix("export ").partition("=")
            if k.strip()==name: value=v.strip().strip('"').strip("'")
    if not value:
        value=subprocess.run(['launchctl','getenv',name],capture_output=True,text=True).stdout.strip()
    if not value or re.search(r'\s',value): raise SystemExit('Missing or invalid '+name)
    return value

def complete(x,key):
    # No redirect following. Only synthetic six-field test records go to the service.
    payload={'model':MODEL,'stream':False,'max_tokens':256,
             'messages':[{'role':'system','content':PROMPT},
                         {'role':'user','content':json.dumps(x,ensure_ascii=False)}]}
    # Intent classification defaults to non-thinking mode. Set 0 to use the provider default.
    if os.environ.get('P5_NO_THINK', '1') != '0':
        # Tongji still reported reasoning tokens with thinking.type alone.
        payload.update(thinking={'type':'disabled'}, reasoning_effort='none')
    conn=direct_connection()
    try:
        conn.request('POST',PATH,json.dumps(payload).encode(),
                     {'Authorization':'Bearer '+key,'Content-Type':'application/json'})
        r=conn.getresponse()
        STATS['http_'+str(r.status)]+=1
        if r.status!=200:
            # Persist only known diagnostic categories. Error bodies can include secrets.
            reason=r.read(4096).decode('utf8',errors='ignore')
            if '当前网络环境不支持' in reason: STATS['unsupported_network']+=1
            if 'API密钥不能为空' in reason: STATS['missing_key']+=1
            return None
        reply=json.loads(r.read(64000))['choices'][0]
        if reply.get('finish_reason')=='length': STATS['length']+=1
        txt=reply['message']['content']
        if not isinstance(txt,str) or not txt: STATS['empty']+=1; return b'{}'
        body=txt.strip().encode()
        if not re.fullmatch(rb'\{\s*"intent"\s*:\s*"[a-z_]+"\s*\}',body) or json.loads(body)['intent'] not in LABELS:
            STATS['invalid']+=1
            return b'{}'
        STATS['valid']+=1
        return body
    except TimeoutError: STATS['timeout']+=1
    except Exception as err: STATS[type(err).__name__]+=1
    finally: conn.close()
    return None

if __name__=='__main__':
    key=credential()
    first=json.loads((ROOT/'research/easystep-ai/cases.json').read_text())['intentCases'][0]
    t=time.monotonic()
    out=complete(first['request'],key)
    status={'host':HOST,'path':PATH,'model':MODEL,'case':'I01','elapsedMs':round((time.monotonic()-t)*1000),
            'status':dict(STATS),'intent':json.loads(out).get('intent') if out else None}
    print(json.dumps(status,ensure_ascii=False))
    if not status['intent']: raise SystemExit(1)
