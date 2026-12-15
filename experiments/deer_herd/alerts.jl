# Paired sensory experiment, independent of the timed full-day trial.
include("fixture.jl")

function observe_alarm(seed;muted=false,pulse=true)
    herd=family(seed)
    states=zeros(UInt8,length(START),WINDOW)
    calls=falses(size(states))
    direct=falses(size(states))
    heard=falses(size(states))
    for t in 0:WINDOW-1
        # Remove only the acoustic signal between ticks, not the visible posture.
        muted && fill!(herd.calling,false)
        obs=Deer.step!(herd;stimulus=pulse ? disturbance(t) : nothing)
        states[:,t+1]=herd.animals.state
        calls[:,t+1]=herd.calling
        direct[:,t+1]=getproperty.(obs,:direct)
        heard[:,t+1]=getproperty.(obs,:heard).>0
    end
    responding=vec(any((states.==H.ALERT).|(states.==H.FLEE);dims=2))
    (;states,calls,direct,heard,responding)
end

function timeline(path,with_calls,visual)
    colors=("#6495c0","#68b49e","#bcc2d2","#8892a0","#cb534c","#ecaf52","#9b78be")
    labels=("移動","採食","休息","睡眠","逃走","警戒","反芻")
    open(path,"w") do io
        println(io,"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 860 596" width="860" height="596">
        <rect width="860" height="596" fill="#faf9f5"/>
        <g font-family="Yu Gothic UI, Meiryo, sans-serif" fill="#203348" font-size="15">
        <text x="32" y="39" font-size="23" font-weight="bold">鹿の群れに警戒が伝わるまで</text>
        <text x="32" y="68">LW の最初の12秒　｜　直接見たのは A だけ　｜　同じ初期条件・同じ乱数列</text>""")
        for (row,trial) in enumerate((with_calls,visual))
            top=120+(row-1)*210
            title=row==1 ? "動作と警戒声" : "動作のみ"
            println(io,"""<text x="32" y="$(top-16)" font-size="17" font-weight="bold">$title</text>""")
            for t in 0:11
                x=170+54t
                println(io,"""<text x="$(x+24)" y="$(top-16)" text-anchor="middle">$(t)秒</text>""")
                for i in eachindex(START)
                    y=top+(i-1)*26
                    letter='A'+i-1
                    state=trial.states[i,t+1]
                    t==0 && println(io,"""<text x="60" y="$(y+17)">$letter</text>""")
                    println(io,"""<rect x="$x" y="$y" width="51" height="23" rx="4" fill="$(colors[state])"><title>$letter $(t)秒 $(labels[state])</title></rect>""")
                    trial.heard[i,t+1] && println(io,"""<circle cx="$(x+25)" cy="$(y+11)" r="3.5" fill="#203348"/>""")
                    trial.direct[i,t+1] && println(io,"""<path d="M$x $y h51" stroke="#203348" stroke-width="3"/>""")
                end
            end
        end
        for (j,k) in enumerate(Deer.ACTIONS)
            x=32+110(j-1)
            println(io,"""<rect x="$x" y="506" width="22" height="16" rx="3" fill="$(colors[k])"/>
                <text x="$(x+30)" y="520">$(labels[k])</text>""")
        end
        println(io,"""<text x="32" y="558">上線は刺激を直接視認した秒、黒丸は警戒声が届いた秒。色はその秒に選んだ行動。</text>
        <text x="32" y="580" font-size="13">行動 seed $(first(SEEDS))　｜　刺激は0〜4秒　｜　下段は警戒声の伝達だけを無効化</text></g></svg>""")
    end
end

function main(out)
    mkpath(out)
    println("Same herd / 30 seconds, stimulus or quiet / calls transmitted or muted")
    for seed in SEEDS
        audible=observe_alarm(seed)
        silent=observe_alarm(seed;muted=true)
        seed==first(SEEDS) && timeline(joinpath(out,"alert.svg"),audible,silent)
        for (muted,trial) in ((false,audible),(true,silent))
            quiet=observe_alarm(seed;muted,pulse=false)
            @assert !any(quiet.direct) && !any(quiet.calls)
            @assert !muted || !any(trial.heard)
            seen=vec(any(trial.direct;dims=2))
            extra=trial.responding .& .!seen .& .!quiet.responding
            println((;seed,muted,seen=findall(seen),heard=findall(vec(any(trial.heard;dims=2))),
                     quiet=findall(quiet.responding),extra=findall(extra)))
        end
    end
end
main(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-herd") : only(ARGS))
