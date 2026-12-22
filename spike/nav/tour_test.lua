-- Walks between the stops of the hand-in tour: one search at a time, kept
-- between plans, cancelled when no longer wanted.
-- lua spike/nav/tour_test.lua
local ns = {}
assert(loadfile("spike/nav/navigation.lua"))("EZpex", ns)
local asked, cancelled, changes = {}, 0, 0
local engine = {
    Find = function(map, from, to, done) asked[#asked + 1] = {from = from, to = to, done = done} return #asked end,
    Cancel = function() cancelled = cancelled + 1 end,
}
local tour = ns.NewTour(engine, nil, function() changes = changes + 1 end)
local function p(x, map) return {map = map or 0, x = x, y = 0} end
tour:set({p(0), p(100), p(300), p(9000), p(10, 1)})
assert(#tour.legs == 3 and #asked == 1, "no leg to another continent, one search at a time")
asked[1].done({p(0), p(50), p(100)})
assert(#tour.legs[1].points == 3 and not tour.legs[1].straight and #asked == 2, "the next walk follows")
asked[2].done(nil, "unreachable")
assert(tour.legs[2].straight and #tour.legs[2].points == 2 and #asked == 2, "no walk, and too far: straight lines")
local before = changes
tour:set({p(0), p(100), p(300), p(9000), p(10, 1)})
assert(#asked == 2 and changes == before, "the same stops change nothing")
tour:set({p(100), p(300), p(9000)})
assert(#asked == 2 and #tour.legs == 2, "a stop done: the walks already searched are kept")
tour:set({p(100), p(700)})
assert(#asked == 3)
tour:set({})
assert(cancelled == 1 and #tour.legs == 0, "leaving the tour cancels its search")
asked[3].done({p(100), p(400), p(700)})
tour:set({p(100), p(700)})
assert(#asked == 4 and tour.legs[1].straight, "a late answer is ignored")
print("Hand-in tour: searches one by one, kept, cancelled")
