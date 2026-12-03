using Test
include(joinpath(@__DIR__,"diary_lexical_retention_analyze.jl"))
const Audit=DiaryLexicalRetentionAnalysis
function audit_day(day_number, reviews; written=true, field=true, retained=true)
    links=Dict("つくる"=>Dict("links"=>Dict("act"=>Dict("support"=>1.0,"active"=>true,"used_since_sleep"=>written))),
        "とちゅう"=>Dict("links"=>Dict("phase"=>Dict("support"=>1.0,"active"=>true,"used_since_sleep"=>written))),
        "みしよう"=>Dict("links"=>Dict("other"=>Dict("support"=>day_number==1 ? 1.0 : 0.05,"active"=>day_number==1,"used_since_sleep"=>false))))
    retained || (links["つくる"]["links"]["act"]["active"]=false)
    note=Dict("expression"=>"つくる とちゅう","ref"=>"episode","meaning_ref"=>"composed","terms"=>[Dict("word"=>"つくる","ref"=>"act"),Dict("word"=>"とちゅう","ref"=>"phase")])
    diary=Dict{String,Any}("entries"=>written ? [Dict("annotations"=>[note,note])] : [])
    field && (diary["vocabulary_use_applied"]=written)
    memory=Dict("words"=>links,"forgetting"=>Dict("reviews"=>reviews))
    Dict("symbol_diary"=>Dict("npc_a"=>diary),"incidental_items"=>Dict("npc_a"=>Dict("alphabet_language"=>Dict("symbol_mb"=>Dict("memory"=>memory)))))
end
@testset "diary audit snapshot boundaries" begin
    rows=[audit_day(1,1),audit_day(2,1),audit_day(3,2;written=false),audit_day(4,2)]
    report=Audit.analyze_document(Dict("daily"=>rows))
    owner=report["actors"]["npc_a"]; summary=owner["summary"]
    @test summary["unique_written_links"]==2
    @test summary["unique_compound_expressions"]==1
    @test summary["days_with_recorded_writing"]==3
    @test summary["write_mark_checks"]==6
    @test summary["write_mark_failures"]==0
    @test summary["next_sleep_checks"]==4
    @test summary["next_sleep_active"]==4
    @test summary["pending_next_sleep"]==2
    @test summary["initial_never_written_inactive_final"]==1
    @test all(row["next_review_day"]==3 for row in owner["next_sleep_followups"] if row["write_day"]<=2)
    @test all(row["longest_daily_writing_streak"]==2 for row in owner["links"])
    @test owner["expressions"][1]["meaning_ref"]=="composed"
    old=Audit.analyze_document(Dict("daily"=>[audit_day(1,1;field=false),audit_day(2,2;written=false,field=false,retained=false)]))
    oldsummary=old["actors"]["npc_a"]["summary"]
    @test oldsummary["days_without_writing_field"]==2
    @test oldsummary["write_mark_checks"]==0
    @test oldsummary["next_sleep_inactive"]==1
end
