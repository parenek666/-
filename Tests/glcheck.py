"""Linux-only integration test of the actual embedded vertex and fragment shaders.
Requires Node.js, EGL and OpenGL ES 2.0. No iOS or browser assertions."""
from ctypes import *
from pathlib import Path
import os,subprocess,re,tempfile,time,json,statistics,struct
root=Path(__file__).resolve().parents[1]
html=(root/'Synapse/Resources/Hub.html').read_text()

os.environ['EGL_PLATFORM']='surfaceless'
E=CDLL('libEGL.so.1')
G=CDLL('libGLESv2.so.2')
ptr=c_void_p
for f in ['eglGetDisplay','eglCreateContext','eglCreatePbufferSurface']:getattr(E,f).restype=ptr
d=ptr(E.eglGetDisplay(0))
assert E.eglInitialize(d,None,None)
a=(c_int*7)(0x3033,1,0x3040,4,0x3025,16,0x3038)
conf=ptr();count=c_int()
assert E.eglChooseConfig(d,a,byref(conf),1,byref(count)) and count.value
p=ptr(E.eglCreatePbufferSurface(d,conf,(c_int*5)(0x3057,256,0x3056,256,0x3038)))
c=ptr(E.eglCreateContext(d,conf,0,(c_int*3)(0x3098,2,0x3038)))
assert E.eglMakeCurrent(d,p,p,c)
pr=G.glCreateProgram();ok=c_int()
for tag,k in [('vs',0x8B31),('fs',0x8B30)]:
 s=c_char_p(re.search('const '+tag+'=\x60(.*?)\x60',html,re.S)[1].encode())
 obj=G.glCreateShader(k)
 G.glShaderSource(obj,1,byref(s),None)
 G.glCompileShader(obj);G.glGetShaderiv(obj,0x8B81,byref(ok))
 if not ok.value:
  log=create_string_buffer(1024)
  G.glGetShaderInfoLog(obj,1024,None,log);print(log.value);exit(1)
 G.glAttachShader(pr,obj)
G.glLinkProgram(pr)
G.glGetProgramiv(pr,0x8B82,byref(ok));assert ok.value
print('GLES shaders linked')

G.glUseProgram(pr);G.glEnable(0x0B71);G.glEnable(0x0B44);G.glFrontFace(0x0900)
G.glViewport(0,0,256,256);G.glClearColor(c_float(0),c_float(0),c_float(0),c_float(0))
for key,tone in [(b'baseA',(.38,.47,1.)),(b'baseB',(.9,.48,1.))]:
 G.glUniform3f(G.glGetUniformLocation(pr,key),*map(c_float,tone))
angle=G.glGetUniformLocation(pr,b'angle')
planet=G.glGetUniformLocation(pr,b'planet')
recipe=html[html.index('class Sculpture'):html.index('class SurfaceGPU')]
dump=recipe+"""
const native=new Sculpture({getContext(){}}),fs=require('fs')
native.gpu=true
for(let i=0;i<31;i++){
 const {p,f,tint,globeEnd}=native.mesh(i)
 if(!p.every(Number.isFinite)||!f.every(v=>v<p.length/6))throw Error('Bad mesh: '+i)
 const header=Buffer.alloc(12)
 ;[globeEnd,p.byteLength,tint.byteLength].forEach((v,j)=>header.writeUInt32LE(v,4*j))
 fs.writeFileSync(i+'.bin',Buffer.concat([header,...[p,tint,f].map(a=>Buffer.from(a.buffer))]))
}
"""
G.glGetString.restype=c_char_p
renderer=G.glGetString(0x1F01).decode()
print(renderer)
def put(name,count,stride,buffer,offset=0):
 loc=G.glGetAttribLocation(pr,name)
 assert loc>=0
 G.glEnableVertexAttribArray(loc)
 G.glVertexAttribPointer(loc,count,0x1406,0,stride,byref(buffer,offset))
results={}
with tempfile.TemporaryDirectory() as work:
 subprocess.run(['node','-e',dump],cwd=work,check=True)
 for i in range(31):
  b=(Path(work)/(str(i)+'.bin')).read_bytes()
  end,n,t=struct.unpack('<III',b[:12])
  pos=create_string_buffer(b[12:12+n])
  tint=create_string_buffer(b[12+n:12+n+t])
  indices=create_string_buffer(b[12+n+t:])
  length=(len(b)-12-n-t)//2
  put(b'position',3,24,pos);put(b'normal',3,24,pos,12);put(b'tint',1,4,tint)
  times=[]
  measured=i in (0,20,23,26,28,30)
  for q in range(24 if measured else 3):
   start=time.perf_counter()
   G.glClear(0x4000|0x0100)
   G.glUniform3f(angle,c_float(.12+q*.17),c_float(-.09-q*.19),c_float(-1.57))
   if end:
    G.glUniform1f(planet,c_float(3 if i==30 else 2 if i==20 else 1))
    G.glDrawElements(4,end,0x1403,indices)
   G.glUniform1f(planet,c_float(0))
   G.glDrawElements(4,length-end,0x1403,byref(indices,end*2))
   G.glFinish()
   times.append(1000*(time.perf_counter()-start))
   assert G.glGetError()==0,(i,'draw')
   if q<3:
    pixels=create_string_buffer(256*256*4)
    G.glReadPixels(0,0,256,256,0x1908,0x1401,pixels)
    assert sum(pixels.raw[2::4])>60*400,(i,'empty surface')
    if q==0 and os.getenv('SYNAPSE_PROOF'):
     Path(os.environ['SYNAPSE_PROOF'],str(i)+'.rgba').write_bytes(pixels.raw)
  if measured:
   results[i]={'p50_ms':round(statistics.median(times[4:]),3),'p95_ms':round(sorted(times[4:])[18],3)}
print('PASS: all 31 models were visible at three angles. 256x256, 20 timed samples per selected figure.')
print(json.dumps(results))
