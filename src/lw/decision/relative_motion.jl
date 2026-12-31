# Egocentric, one sample interval. No identity, world state, injury estimate,
# social credit or target action. The input velocity is inferred from sight.
function relative_approach(position,velocity,step,diameter,walk,lookahead;proximity=0.)
    x,z=position
    dx,dz=step.-velocity
    radius=hypot(x,z)
    inward=x*dx+z*dz
    finish=hypot(x-dx,z-dz)
    inward>0 || return (;closing=0.,closest=radius,finish,pressure=0.)
    relative2=dx^2+dz^2
    closing=inward/radius
    time=inward/relative2
    # The next observation is one tick away. Only the forecast frozen for
    # feedback stops there. Anticipation may extend past the next sample.
    closest=time>=1 ? finish : abs(x*dz-z*dx)/sqrt(relative2)
    miss2=(x*dz-z*dx)^2/relative2
    # A shallow crossing can have low radial speed and still be near.
    # Retain time-to-close pressure without counting a second encounter.
    urgency=proximity/(1+(radius/closing/lookahead)^2)
    fast=(closing^2/walk)/(1+(time/lookahead)^2)
    pressure=max(urgency,fast)/(1+miss2/diameter^2)^2
    (;closing,closest,finish,pressure)
end
