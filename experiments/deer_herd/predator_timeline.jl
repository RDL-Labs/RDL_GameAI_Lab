# Render only the observer log. The predator row shows its chosen target,
# even when the visible threat is a different distance from each deer.
const TIMELINE_SECONDS=18 # LW seconds, one column per observation
function predator_timeline(path,examples;subject="幼獣を追う捕食者",labels=nothing)
    palette=("#bbd4df","#69bea4","#ccced6","#998ac5","#e46343","#f1be4f","#c8b7e1")
    names=("A","B   母","C   母","D","E   子","F   子")
    height=182+216*length(examples)
    show_rest=any(d!==nothing && d.state in (H.REST,Deer.RUMINATE)
                  for row in examples for r in row.trace[1:TIMELINE_SECONDS] for d in r.deer)
    open(path,"w") do io
        println(io,"""<svg xmlns="http://www.w3.org/2000/svg" width="936" height="$height" viewBox="0 0 936 $height">
        <title>鹿の群れと$(subject)。8日目の同じ群れで$(length(examples))条件を比較</title>
        <rect width="936" height="$height" fill="#f6f6f2"/>
        <g font-family="Yu Gothic UI, Meiryo, sans-serif" fill="#183345" font-size="15">
        <text x="30" y="41" font-size="24" font-weight="bold">$(subject)に、群れはどう反応したか</text>
        <text x="30" y="71">8日目の夜　｜　母 B と子 E、母 C と子 F　｜　同じ6頭と捕食者1頭、配置後の18秒間</text>""")
        for (j,(k,label)) in enumerate(((H.SEARCH,"移動"),(H.GRAZE,"採食"),(H.ALERT,"警戒"),(H.FLEE,"逃走")))
            x=30+85(j-1)
            println(io,"""<rect x="$x" y="91" width="19" height="16" rx="3" fill="$(palette[k])"/>
            <text x="$(x+25)" y="105">$label</text>""")
        end
        println(io,"""<path d="M385 92h20" stroke="#183345" stroke-width="3"/><text x="411" y="105">直接視認</text>
        <circle cx="516" cy="99" r="3.5" fill="#183345"/><text x="528" y="105">警戒声を聴取</text>
        <text x="663" y="105" font-weight="bold">×　捕獲</text><text x="776" y="105">数字は経過秒</text>""")
        if show_rest
            println(io,"""<rect x="30" y="116" width="19" height="16" rx="3" fill="$(palette[H.REST])"/>
            <text x="55" y="130">休息</text>
            <rect x="115" y="116" width="19" height="16" rx="3" fill="$(palette[Deer.RUMINATE])"/>
            <text x="140" y="130">反芻</text>""")
        end
        if labels!==nothing
            println(io,"""<path d="M302 124h17" stroke="#6c2c1a" stroke-width="3"/>
            <text x="326" y="130">逃走を選んだが動けず</text>""")
        end
        for (panel,row) in enumerate(examples)
            top=170+(panel-1)*216
            side=get(row.approach,:east,false) ? "A の東" : row.approach.anchor==5 ? "E の北" : "F の南"
            header=labels===nothing ? side*"　距離 "*string(abs(row.approach.offset)) : labels[panel]
            println(io,"""<text x="30" y="$(top-16)" font-weight="bold">$header</text>""")
            for i in 0:6
                name=i==0 ? "追跡対象" : names[i]
                println(io,"""<text x="43" y="$(top+22i+15)">$name</text>""")
            end
            for r in row.trace[1:TIMELINE_SECONDS]
                x=166+41r.elapsed
                println(io,"""<text x="$(x+19)" y="$(top-16)" text-anchor="middle">$(r.elapsed)</text>""")
                if r.target!=0
                    letter=Char('A'+r.target-1)
                    println(io,"""<rect x="$x" y="$top" width="39" height="20" rx="3" fill="#25465c"/>
                    <text x="$(x+19)" y="$(top+15)" text-anchor="middle" fill="white">$letter</text>""")
                end
                for i in eachindex(names)
                    d=r.deer[i]
                    d===nothing && continue
                    y=top+22i
                    println(io,"""<rect x="$x" y="$y" width="39" height="20" rx="3" fill="$(palette[d.state])"/>""")
                    d.direct && println(io,"""<path d="M$x $(y+1)h39" stroke="#183345" stroke-width="3"/>""")
                    d.heard>0 && println(io,"""<circle cx="$(x+19)" cy="$(y+11)" r="3" fill="#183345"/>""")
                    if labels!==nothing && d.state==H.FLEE && !d.moved
                        println(io,"""<path d="M$(x+11) $(y+16)h17" stroke="#6c2c1a" stroke-width="3"/>""")
                    end
                    r.victim==i && println(io,"""<path d="M$(x+2) $(y+5)l10 11m0 -11l-10 11" stroke="#162334" stroke-width="2.6"/>""")
                end
            end
        end
        println(io,"""<text x="30" y="$(height-26)" fill="#4c6271">捕獲後は空欄。追跡対象は捕食者側の記録で、鹿には伝わらない。両者のシード $(CASE.seed)</text></g></svg>""")
    end
end
