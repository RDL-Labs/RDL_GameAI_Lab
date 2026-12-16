using Test
include("rut_patrol_audit.jl")

# Two pairs are stationed apart. Sight is artificial only in these unit tests.
function two_pairs!(audit,start,stag_x,seen;span=PATROL_RULE.hold,pair_x=60.,alive=0x0f)
    frame=zeros(UInt64,ALIVE_ROW+length(STAGS))
    for (j,x) in ((1,0.),(2,2.),(3,pair_x),(4,pair_x+2.),(audit.id,stag_x))
        frame[2j-1]=reinterpret(UInt64,x)
    end
    frame[ALIVE_ROW]=UInt64(alive) | id_bit(audit.id)
    groups=doe_components!(zeros(UInt64,length(DOES)),frame)
    for t in start:PATROL.sample:start+span
        audit_contact!(audit,frame,groups,UInt64(seen),t)
    end
end

@testset "Transfers and returns require two groups" begin
    i=first(STAGS)
    audit=StagAudit(i,PATROL_RULE.hold)
    two_pairs!(audit,0,1.,0x03)
    finish_patrol_day!(audit,1)
    two_pairs!(audit,DAY,61.,0x0c)
    finish_patrol_day!(audit,2)
    two_pairs!(audit,2DAY,1.,0x03)
    finish_patrol_day!(audit,3)
    @test audit.seen_days[1:4]==[2,2,1,1]
    @test audit.recontacts[1].identified==[1,2]
    @test audit.recontacts[1].day==3 && !haskey(audit.recontacts,2)
    for legs in (audit.legs,audit.daily_legs)
        @test length(legs)==2 && all(l->l.separate,legs)
        @test legs[1].left==[(1,2)] && legs[1].joined==[(3,4)]
        @test legs[1].from.point==(1.,0.) && legs[1].to.point==(61.,0.)
        @test patrol_loops(legs)==[2]
    end
    brief=StagAudit(i,PATROL_RULE.hold)
    two_pairs!(brief,0,1.,0x03;span=PATROL_RULE.hold-PATROL.sample)
    @test brief.previous===nothing
    two_pairs!(brief,DAY,1.,0x01)
    @test brief.previous===nothing
    ambiguous=StagAudit(i,0)
    two_pairs!(ambiguous,0,6.,0x0f;pair_x=12.)
    @test ambiguous.previous===nothing
    merged=StagAudit(i,0)
    two_pairs!(merged,0,4.,0x03;pair_x=8.)
    @test merged.previous.group==0x0f
    two_pairs!(merged,DAY,61.,0x0c)
    @test isempty(merged.legs)
    short=StagAudit(i,0)
    two_pairs!(short,0,1.,0x03;pair_x=PATROL_RULE.away)
    two_pairs!(short,DAY,1. + PATROL_RULE.away,0x0c;pair_x=PATROL_RULE.away)
    @test isempty(short.legs)
    incomplete=StagAudit(i,0)
    two_pairs!(incomplete,0,1.,0x03)
    two_pairs!(incomplete,DAY,61.,0x0c;alive=0x0d)
    @test !only(incomplete.legs).separate
    @test isempty(only(incomplete.legs).left)

    mktempdir() do out
        records=(stags=[(;id=i,legs=audit.legs,daily_legs=audit.daily_legs)],)
        frames=patrol_frames()
        fill!(frames,0)
        frames[ALIVE_ROW,:].=0x0f
        frames[5,:].=frames[7,:].=reinterpret(UInt64,60.)
        for merged_sample in (false,true)
            open(joinpath(out,"samples.bin"),"w") do io
                write(io,frames)
                middle=copy(frames)
                if merged_sample
                    middle[5,1]=reinterpret(UInt64,2.)
                end
                write(io,middle)
                write(io,frames)
            end
            trips=group_round_trips(out,records)
            @test length(trips)==2 && all(t->t.unchanged && t.linked==Int(merged_sample),trips)
        end
        push!(audit.legs[2].from.group,5)
        @test !first(group_round_trips(out,records)).unchanged
        pop!(audit.legs[2].from.group)
    end
end

@testset "Read the binary record across days and check the complete length" begin
    mktempdir() do out
        frames=patrol_frames()
        fill!(frames,0)
        frames[ALIVE_ROW,:].=id_bit(last(STAGS)+1)-1
        frames[ALIVE_ROW+1,:].=0x03
        open(joinpath(out,"samples.bin"),"w") do io
            write(io,frames)
            frames[ALIVE_ROW+1,:].=0x01
            write(io,frames)
        end
        row=(;alive=last(STAGS),deaths=Int[],seconds=0.,active=fill(DAY,3),
            seen=[DAY,0,0],smell=zeros(Int,3),misses=zeros(Int,3),travel=zeros(3))
        write(joinpath(out,"days.jsonl"),join([JSON3.write((;row...,day)) for day in 1:2],"\n"))
        write(joinpath(out,"completed.json"),JSON3.write((;complete=true,requested=2,days=2)))
        report=audit_patrol(out;record_daily=true)
        @test first(report.stags).seen_days[1:2]==[2,1]
        @test first(report.stags).group_samples==size(frames,2)-PATROL_RULE.hold÷PATROL.sample
        @test only(first(report.stags).annual).seen==2DAY
        @test isempty(last(report.stags).identified)
        sightings=JSON3.read(read(joinpath(out,"sightings.json")))
        @test sightings[1][1][2]==size(frames,2) && sightings[2][1][2]==0
        open(joinpath(out,"samples.bin"),"a") do io
            write(io,frames)
        end
        @test_throws AssertionError audit_patrol(out)
    end
end
