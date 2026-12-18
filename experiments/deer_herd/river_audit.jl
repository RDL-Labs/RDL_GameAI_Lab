# Offline, sampled observations only. No region, bank or camp cue enters step!
include("breeding.jl")
module CampReference
include("../../src/lw/world/island_district.jl")
end

# These windows cover one continuous channel per row on this island. A trip
# beyond a window can go around the source and is not evidence of swimming.
const BANK_WINDOW=(half_width=110,half_height=80)
const CAMP_WINDOW=(centre=CampReference.ISLAND_DISTRICT.anchor,half=CampReference.ISLAND_DISTRICT.side/2)

function island_sample(island,x,z)
    cfg=Deer.ISLAND_TERRAIN
    i=1+floor(Int,(x+cfg.side/2)/cfg.cell)
    j=1+floor(Int,(z-cfg.centre_z+cfg.side/2)/cfg.cell)
    island.surface[i,j]
end

function bank_sections(surface,reach)
    cfg=Deer.ISLAND_TERRAIN
    stride=cfg.cell
    left=reach.x-BANK_WINDOW.half_width
    south=reach.z-BANK_WINDOW.half_height
    bounds=Tuple{Int,Int}[]
    for z in south:stride:reach.z+BANK_WINDOW.half_height-1
        j=1+floor(Int,(z-cfg.centre_z+cfg.side/2)/stride)
        channel=[x for x in left:stride:reach.x+BANK_WINDOW.half_width-1
                 if surface[1+(x+cfg.side÷2)÷stride,j]==H.WATER]
        @assert !isempty(channel) && all(==(stride),diff(channel))
        push!(bounds,(first(channel),last(channel)+stride))
    end
    (;reach,left,south,bounds)
end

function bank_at(section,x,z)
    section.left<=x<section.reach.x+BANK_WINDOW.half_width || return :outside
    row=1+floor(Int,(z-section.south)/Deer.ISLAND_TERRAIN.cell)
    checkbounds(Bool,section.bounds,row) || return :outside
    west,east=section.bounds[row]
    x<west ? :west : x>=east ? :east : :water
end

mutable struct BankTrace
    bank::Symbol
    wet::Bool
end
BankTrace()=BankTrace(:outside,false)
function bank_event!(trace,side)
    if side==:water
        trace.wet=true
        return :none
    end
    before=trace.bank
    result=if !trace.wet
        :none
    elseif before==:outside || side==:outside
        :unresolved
    else
        before==side ? :returned : :crossed
    end
    trace.bank=side
    trace.wet=false
    result
end

function audit_banks(dir,days;on_sample=nothing)
    days>0 || throw(ArgumentError("positive day count required"))
    founders=bank_founders()
    starts=Deer.Point[f.point for f in founders]
    origins=Symbol[f.reach for f in founders]
    island=Deer.island_map()
    areas=[bank_sections(island.surface,r) for r in RIVER_REACHES]
    frames=DAY÷FAMILY_SAMPLE
    traces=[BankTrace() for _ in areas, _ in founders]
    visits=NamedTuple[]
    events=NamedTuple[]
    # A long excursion can cross downstream of the initial reach. Keep the
    # last and next dry sample for checking those episodes on the island map.
    wet_trips=NamedTuple[]
    previous_land=fill((NaN,NaN),length(founders))
    wet_run=zeros(Int,length(founders))
    nearest=fill(Inf,length(founders))
    farthest=fill(0.,length(founders))
    in_channel=zeros(Int,length(founders))
    by_channel=zeros(Int,length(founders))
    anywhere_wet=zeros(Int,length(founders))
    other_bank=zeros(Int,length(founders))
    water_ids=Set{Int}()
    water_samples=0
    lastday=nothing
    open(joinpath(dir,"family.bin"),"r") do io
        open(joinpath(dir,"days.jsonl")) do rows
            for day in 1:days
                row=JSON3.read(readline(rows))
                @assert row.day==day
                n=length(nearest)
                bytes=frames*n*(2sizeof(Float64)+sizeof(UInt8))
                block=IOBuffer(read(io,bytes))
                inside=zeros(Int,n)
                for tick in 1:frames, id in 1:n
                    x,z,state=read(block,Float64),read(block,Float64),read(block,UInt8)
                    if day==tick==1
                        @assert (x,z)==starts[id]
                    end
                    iszero(state) && continue
                    on_sample===nothing || on_sample(day,id,x,z)
                    dx,dz=(x,z).-CAMP_WINDOW.centre
                    h=CAMP_WINDOW.half
                    inside[id]+=(-h<=dx<h && -h<=dz<h)
                    nearest[id]=min(nearest[id],hypot(dx,dz))
                    material=island_sample(island,x,z)
                    if material==H.WATER
                        water_samples+=1
                        push!(water_ids,id)
                        wet_run[id]+=1
                    else
                        if wet_run[id]>0
                            push!(wet_trips,(;id,exit_day=day,exit_second=(tick-1)*FAMILY_SAMPLE,
                                samples=wet_run[id],from=previous_land[id],to=(x,z)))
                            wet_run[id]=0
                        end
                        previous_land[id]=(x,z)
                    end
                    if id<=length(founders)
                        anywhere_wet[id]+=material==H.WATER
                        farthest[id]=max(farthest[id],Deer.distance((x,z),starts[id]))
                    end
                    for (j,area) in pairs(areas)
                        side=bank_at(area,x,z)
                        if id<=length(founders) && side!=:outside && area.reach.name==origins[id]
                            in_channel[id]+=side==:water
                            by_channel[id]+=material==H.BANK
                            if side!=:water && side!=founders[id].side && other_bank[id]==0
                                # A different bank after an absence need not imply swimming.
                                other_bank[id]=day
                            end
                        end
                        event=bank_event!(traces[j,id],side)
                        event==:none || push!(events,(;day,second=(tick-1)*FAMILY_SAMPLE,id,
                            reach=area.reach.name,event,side,x,z))
                    end
                end
                @assert eof(block)
                for id in findall(>(0),inside)
                    push!(visits,(;day,id,samples=inside[id]))
                end
                # Newborns appear in observations the day after birth.
                added=length(row.energy)-n
                @assert added>=0
                if added>0
                    traces=hcat(traces,[BankTrace() for _ in areas, _ in 1:added])
                    append!(nearest,fill(Inf,added))
                    append!(previous_land,fill((NaN,NaN),added))
                    append!(wet_run,zeros(Int,added))
                end
                lastday=row
            end
        end
    end
    cohorts=[let ids=findall(f->f.reach==reach.name && f.side==side,founders)
        (;reach=reach.name,side,ids,nearest=minimum(nearest[ids]),farthest=maximum(farthest[ids]),
          bank_samples=sum(by_channel[ids]),water_samples=sum(in_channel[ids]),
          island_water_samples=sum(anywhere_wet[ids]),visitors=sort(unique(v.id for v in visits if v.id in ids)),
          opposite=[(;id,day=other_bank[id]) for id in ids if other_bank[id]>0])
    end for reach in RIVER_REACHES for side in BANK_SIDES]
    @assert water_samples==sum(t->t.samples,wet_trips;init=0)+sum(wet_run)
    (;days,alive=lastday.alive,pregnant=lastday.pregnant,sample_seconds=FAMILY_SAMPLE,
      window=BANK_WINDOW,camp=CAMP_WINDOW,cohorts,visits,events,water_samples,water_ids=sort(collect(water_ids)),
      wet_trips,unfinished_water_samples=sum(wet_run),
      pending=count(t->t.wet,traces),reach_crossings=count(e->e.event==:crossed,events))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("river_audit.jl directory days")
    println(JSON3.write(audit_banks(ARGS[1],parse(Int,ARGS[2]))))
end
