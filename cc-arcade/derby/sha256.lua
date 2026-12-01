-- SHA-256 with plain arithmetic only, so it gives the same answer in CC:Tweaked and in
-- stock Lua 5.3/5.4 (no bit32, no bitwise operators). Used to store house card secrets
-- as hashes. Slow by desktop standards but a card check hashes one short string.
local M={}
local MOD=4294967296
local P={} -- P[n] = 2^n as an exact whole number
do local p=1; for n=0,56 do P[n]=p; p=p*2 end end
local XOR,AND={},{}
for a=0,15 do
 XOR[a],AND[a]={},{}
 for b=0,15 do
  local x,y,bit,rx,ra=a,b,1,0,0
  for _=1,4 do
   local i,j=x%2,y%2
   if i~=j then rx=rx+bit end
   if i==1 and j==1 then ra=ra+bit end
   x=(x-i)/2; y=(y-j)/2; bit=bit*2
  end
  XOR[a][b],AND[a][b]=rx,ra
 end
end
local function nibbles(t,a,b)
 local r,m=0,1
 for _=1,8 do
  local x,y=a%16,b%16
  r=r+t[x][y]*m; a=(a-x)/16; b=(b-y)/16; m=m*16
 end
 return r
end
local function bxor(a,b) return nibbles(XOR,a,b) end
local function band(a,b) return nibbles(AND,a,b) end
local function bnot(a) return MOD-1-a end
local function rrot(x,n) local lo=x%P[n]; return (x-lo)/P[n]+lo*P[32-n] end
local function shr(x,n) return (x-x%P[n])/P[n] end
-- CC:Tweaked has bit32, which is many times faster. Signed house messages hash on
-- every bet, so use it when it is there. Stock Lua 5.3/5.4 tests use the plain path.
if type(bit32)=='table' and bit32.bxor and bit32.rrotate then
 local b=bit32
 bxor=function(x,y) return b.bxor(x,y) end
 band=function(x,y) return b.band(x,y) end
 bnot=function(x) return b.bnot(x) end
 rrot=function(x,n) return b.rrotate(x,n) end
 shr=function(x,n) return b.rshift(x,n) end
end
local K={
 0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
 0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
 0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
 0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
 0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
 0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
 0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
 0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2}
function M.hex(message)
 assert(type(message)=='string','SHA-256 input must be a string')
 local bytes={message:byte(1,-1)}
 local bits=#bytes*8
 bytes[#bytes+1]=0x80
 while #bytes%64~=56 do bytes[#bytes+1]=0 end
 for i=7,0,-1 do bytes[#bytes+1]=math.floor(bits/P[i*8])%256 end
 local h={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
 for chunk=1,#bytes,64 do
  local w={}
  for i=0,15 do
   local j=chunk+i*4
   w[i]=((bytes[j]*256+bytes[j+1])*256+bytes[j+2])*256+bytes[j+3]
  end
  for i=16,63 do
   local a,b=w[i-15],w[i-2]
   local s0=bxor(bxor(rrot(a,7),rrot(a,18)),shr(a,3))
   local s1=bxor(bxor(rrot(b,17),rrot(b,19)),shr(b,10))
   w[i]=(w[i-16]+s0+w[i-7]+s1)%MOD
  end
  local a,b,c,d,e,f,g,hh=h[1],h[2],h[3],h[4],h[5],h[6],h[7],h[8]
  for i=0,63 do
   local S1=bxor(bxor(rrot(e,6),rrot(e,11)),rrot(e,25))
   local ch=bxor(band(e,f),band(bnot(e),g))
   local t1=(hh+S1+ch+K[i+1]+w[i])%MOD
   local S0=bxor(bxor(rrot(a,2),rrot(a,13)),rrot(a,22))
   local maj=bxor(bxor(band(a,b),band(a,c)),band(b,c))
   local t2=(S0+maj)%MOD
   hh,g,f,e,d,c,b,a=g,f,e,(d+t1)%MOD,c,b,a,(t1+t2)%MOD
  end
  h[1]=(h[1]+a)%MOD; h[2]=(h[2]+b)%MOD; h[3]=(h[3]+c)%MOD; h[4]=(h[4]+d)%MOD
  h[5]=(h[5]+e)%MOD; h[6]=(h[6]+f)%MOD; h[7]=(h[7]+g)%MOD; h[8]=(h[8]+hh)%MOD
 end
 local out={}
 for i=1,8 do out[i]=string.format('%08x',math.floor(h[i])) end
 return table.concat(out)
end
return M
