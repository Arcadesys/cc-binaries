-- Shared launcher for the Pine3D casino games: display choice, palette restore and
-- live-or-exhibition wallet. Args: --terminal | --monitor NAME | --demo | --no-pad
local M={}
function M.target(args)
 for i,a in ipairs(args) do
  if a=='--terminal' then return term.current() end
  if a=='--monitor' then local m=assert(peripheral.wrap(args[i+1] or ''),'No monitor named '..tostring(args[i+1])); m.setTextScale(1); return m end
 end
 return require('derby.ui').target()
end
-- Live play needs this computer configured as a house station (house setup station ...).
function M.wallet(args,game,name)
 local w=require('casino.wallet')
 for _,a in ipairs(args) do if a=='--demo' or a=='demo' then return w.exhibition(name) end end
 -- Test mode (house test on) wins over the house: a pretend card, pretend credits.
 local test=require('casino.testmode')
 if test.active() then return test.wallet(name) end
 local c=require('derby.config').read()
 -- A cabinet offers PRACTICE when no card is in; a cashier computer stays live only.
 if c and c.role=='station' then return w.house(game,name) end
 if c and c.role=='cashier' then return w.live(game,name) end
 return w.exhibition(name)
end
-- The controller: a game on a monitor puts its buttons on the computer's own screen
-- (casino/buttons.lua), if that screen has colour. --no-pad keeps them on the monitor.
-- Pine Jack also pops them up beside the cards (popup).
function M.pad(args,t,popup)
 local buttons=require('casino.buttons')
 local home=term.current()
 for _,a in ipairs(args) do if a=='--no-pad' then return end end
 if t==home or not home.isColor() then return end
 buttons.pad,buttons.popup=home,popup and true or false
 home.setBackgroundColor(colors.black); home.clear()
end
-- start(target, wallet) runs the game; the terminal and palette are restored afterwards.
function M.run(args,game,name,start)
 local t=M.target(args)
 local restore=require('derby.palette').save(t)
 local old=term.current()
 local buttons=require('casino.buttons')
 M.pad(args,t,game=='pinejack')
 local ok,err=xpcall(function() start(t,M.wallet(args,game,name)) end,debug.traceback)
 buttons.pad,buttons.popup=nil,false
 term.redirect(old); restore()
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
 if not ok then error(err,0) end
end
return M
