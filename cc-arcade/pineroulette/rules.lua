-- Pine Roulette rules: a small wheel of 16 pockets, 0 to 15, and eight places to bet.
-- 0 is GREEN. Of 1 to 15, seven are RED and eight are BLACK, alternating round the wheel.
-- 0 loses every bet except a bet on 0.
--
-- Payouts give the house a small edge on every bet. Odds are "win X for every Y bet":
--   0 ................. 1 number   14 to 1   (house edge 6.25%)
--   1-5, 6-10, 11-15 .. 5 numbers   2 to 1   (6.25%)
--   EVEN, RED ......... 7 numbers   6 to 5   (3.75%)
--   ODD, BLACK ........ 8 numbers   4 to 5   (10%)
-- EVEN and RED cover seven numbers and ODD and BLACK eight, because 1 to 15 has seven
-- even numbers and eight odd ones. Chips come in fives so every win is whole credits.
-- To change a payout, edit `pays` below; tests/run.lua checks the edge stays positive.
local M={}
-- Pockets in wheel order, starting at 0.
M.wheel={0,11,3,14,6,9,13,2,8,5,10,12,1,7,15,4}
M.red={[1]=true,[3]=true,[6]=true,[8]=true,[10]=true,[13]=true,[15]=true}
M.chips={5,10,20,25,50}
-- Bets in board order. covers(n) says whether pocket n wins the bet.
M.bets={
 {name='low',label='1-5',covers=function(n) return n>=1 and n<=5 end,pays={2,1}},
 {name='mid',label='6-10',covers=function(n) return n>=6 and n<=10 end,pays={2,1}},
 {name='high',label='11-15',covers=function(n) return n>=11 and n<=15 end,pays={2,1}},
 {name='zero',label='0',covers=function(n) return n==0 end,pays={14,1}},
 {name='even',label='EVEN',covers=function(n) return n>0 and n%2==0 end,pays={6,5}},
 {name='odd',label='ODD',covers=function(n) return n%2==1 end,pays={4,5}},
 {name='red',label='RED',covers=function(n) return M.red[n]==true end,pays={6,5}},
 {name='black',label='BLACK',covers=function(n) return n>0 and not M.red[n] end,pays={4,5}},
}
M.byName={}
for i,b in ipairs(M.bets) do b.index=i; M.byName[b.name]=b end
-- 'GREEN', 'RED' or 'BLACK': always said in words, never by colour alone.
function M.colour(n)
 if n==0 then return 'GREEN' end
 return M.red[n] and 'RED' or 'BLACK'
end
-- "7 RED ODD", "0 GREEN".
function M.describe(n)
 if n==0 then return '0 GREEN' end
 return ('%d %s %s'):format(n,M.colour(n),n%2==0 and 'EVEN' or 'ODD')
end
-- "2 TO 1".
function M.odds(bet) return ('%d TO %d'):format(bet.pays[1],bet.pays[2]) end
-- Credits back (stake plus winnings) for stake on bet when n comes up. Whole credits;
-- a stake that isn't a multiple of the odds rounds the winnings down.
function M.back(bet,stake,n)
 if not bet.covers(n) or stake<=0 then return 0 end
 return stake+math.floor(stake*bet.pays[1]/bet.pays[2])
end
-- stakes: {name=credits}. Total staked, total back on pocket n, and the winning bet names.
function M.staked(stakes) local s=0; for _,v in pairs(stakes) do s=s+v end; return s end
function M.payout(stakes,n)
 local total,wins=0,{}
 for _,bet in ipairs(M.bets) do
  local back=M.back(bet,stakes[bet.name] or 0,n)
  if back>0 then total=total+back; wins[bet.name]=back end
 end
 return total,wins
end
-- The most the board can pay back on any pocket: what the house reserves on SPIN.
function M.maximum(stakes)
 local most=0
 for n=0,15 do local back=M.payout(stakes,n); if back>most then most=back end end
 return most
end
-- Position of pocket n on the wheel (1-based).
function M.slot(n) for i,v in ipairs(M.wheel) do if v==n then return i end end end
-- House edge of a bet, 0 to 1, from the payout and how many pockets it covers.
function M.edge(bet)
 local back=0
 for n=0,15 do back=back+M.back(bet,bet.pays[2]*10,n) end
 return 1-back/(16*bet.pays[2]*10)
end
return M
