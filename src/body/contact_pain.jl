# Local contact sensation in the body's (right, forward) frame.
# Neither person identity nor a world position is part of the sensation.
module ContactPain
function sensation(normal,yaw,closing_speed,reference_speed)
    sn,cs=sincosd(yaw)
    x,z=normal
    direction=(x*cs-z*sn,x*sn+z*cs)
    # Smooth, weak for brushes. One ordinary step/s of normal compression
    # is one unit of pain. Repeated pressure produces a fresh sample.
    level=(max(0.,closing_speed)/reference_speed)^2
    (;direction,level)
end

function cost(samples,step)
    sum(samples;init=0.) do s
        inward=step[1]*s.direction[1]+step[2]*s.direction[2]
        s.level*max(0.,inward)
    end
end
end
