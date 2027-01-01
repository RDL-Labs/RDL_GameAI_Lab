# Opt-in daylight geometry, sampled when building the plant, never by
# the viewer. One local stream per tree, independent of stock and actor RNG.
using Random: Xoshiro

# Trial dimensions in LW. Keep the root upright across the existing
# .22–.79 bark band. The shoulder connects even to the thinnest fruit tree.
const TREE_FORM=(radius_spread=.15, base_levels=(.085,.295,.505,.715),
    shoulder=.96, joint_radius=.165, lean=.10, fork_radius=.18,
    fork_reach=(.13,.245), fork_rise=(.105,.21), fork_splay=35.,
    leaf_radius=(.50,.64), leaf_rise=(.50,.62), leaf_reach=.085,
    fruit_down=25.,fruit_radius=.102)

function shaped_tree!(bare,site,x,z,nominal_radius)
    rng=Xoshiro(UInt64(site.tree_seed))
    form=TREE_FORM
    sample(bounds)=first(bounds)+rand(rng)*(last(bounds)-first(bounds))
    thickness=nominal_radius*(1+form.radius_spread*(2rand(rng)-1))
    # Respect a trunk already installed by the village mesh.
    existing=get(site,:target_trunk,nothing)
    radius=existing===nothing ? thickness : existing.radius
    for y in form.base_levels
        push!(bare,Ball(x,y,z,radius,STEM_COLOR))
    end
    dx,dz=(form.lean*rand(rng)).*sincospi(2rand(rng))
    joint=(x+dx,z+dz)
    push!(bare,Ball(joint[1],form.shoulder,joint[2],form.joint_radius,STEM_COLOR))
    azimuth=360rand(rng)
    for side in (0.,180.)
        direction=sincosd(azimuth+side+form.fork_splay*(2rand(rng)-1))
        branch=joint.+sample(form.fork_reach).*direction
        height=form.shoulder+sample(form.fork_rise)
        push!(bare,Ball(branch[1],height,branch[2],form.fork_radius,STEM_COLOR))
        crown=branch.+(dx,dz).+form.leaf_reach.*direction
        push!(bare,Ball(crown[1],height+sample(form.leaf_rise),crown[2],
            sample(form.leaf_radius),LEAF_COLOR))
    end
    bare
end

# Place fruit on the outer surface of the two lobes. Keeping the original
# ring here would leave fruit in mid-air beside a narrower crown.
function crown_fruit(bare,azimuth)
    u,v=sincosd(azimuth)
    down,reach=sincosd(TREE_FORM.fruit_down)
    dx,dy,dz=u*reach,-down,v*reach
    support(b)=b.x*dx+b.y*dy+b.z*dz+b.radius
    leaf=argmax(support,(b for b in bare if b.color==LEAF_COLOR))
    Ball(leaf.x+dx*leaf.radius,leaf.y+dy*leaf.radius,leaf.z+dz*leaf.radius,
        TREE_FORM.fruit_radius,0xed3424)
end
