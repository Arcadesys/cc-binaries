-- Held keys and taps become the controls a driver holds; other keys are one-shot commands.
-- A monitor can't tell how long it is touched, so a tap on LEFT, RIGHT or BRAKE holds it
-- for a moment, and GAS stays down until BRAKE (or a second tap). On the computer's own
-- screen the mouse can hold a button down like a pedal.
local world=require('pine500.world')
local M={}
local Input={}; Input.__index=Input
local PULSE={[world.LEFT]=3,[world.RIGHT]=3,[world.BRAKE]=7}
M.bits={gas=world.GAS,brake=world.BRAKE,left=world.LEFT,right=world.RIGHT}
local HOLD={up=world.GAS,w=world.GAS,down=world.BRAKE,s=world.BRAKE,space=world.BRAKE,
 left=world.LEFT,a=world.LEFT,right=world.RIGHT,d=world.RIGHT}
local COMMAND={enter='start',numPadEnter='start',r='retry',f1='help',h='help',p='menu',backspace='quit',
 m='course',l='laps',e='level',v='camera',t='assist'}
local function codes(names)
 local out={}
 for name,v in pairs(names) do if keys and keys[name] then out[keys[name]]=v end end
 return out
end
function M.new()
 return setmetatable({held={},pulses={},auto=false,holds=codes(HOLD),commands=codes(COMMAND)},Input)
end
function M.hit(buttons,x,y)
 for _,b in ipairs(buttons or {}) do
  if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then return b.id end
 end
end
-- Returns a command, 'held' when the controls changed, or nil.
function Input:event(e,buttons,monitorName)
 local kind=e[1]
 if kind=='key' then
  local b=self.holds[e[2]]
  if b then
   if b==world.GAS or b==world.BRAKE then self.auto=false end
   if self.held[e[2]] then return nil end
   self.held[e[2]]=b; return 'held'
  end
  if e[3] then return nil end
  return self.commands[e[2]]
 elseif kind=='key_up' then
  if self.held[e[2]] then self.held[e[2]]=nil; return 'held' end
  return nil
 elseif kind=='mouse_up' then
  if self.held.mouse then self.held.mouse=nil; return 'held' end
  return nil
 end
 local id
 if kind=='monitor_touch' then
  if e[2]~=monitorName then return nil end
  id=M.hit(buttons,e[3],e[4])
 elseif kind=='mouse_click' then
  if monitorName then return nil end
  id=M.hit(buttons,e[3],e[4])
 end
 if not id then return nil end
 local b=M.bits[id]
 if not b then return id end
 if b==world.GAS then self.auto=not self.auto
 else
  if b==world.BRAKE then self.auto=false end
  if kind=='mouse_click' then self.held.mouse=b end
  self.pulses[world.LEFT],self.pulses[world.RIGHT]=nil,nil
  self.pulses[b]=PULSE[b]
 end
 return 'held'
end
function Input:mask()
 local on={}
 for _,b in pairs(self.held) do on[b]=true end
 for b in pairs(self.pulses) do on[b]=true end
 if self.auto and not on[world.BRAKE] then on[world.GAS]=true end
 local m=0; for b in pairs(on) do m=m+b end
 return m
end
-- Once a tick, after the controls were read.
function Input:decay() for b,n in pairs(self.pulses) do self.pulses[b]=n>1 and n-1 or nil end end
function Input:clear() self.held={}; self.pulses={}; self.auto=false end
return M
