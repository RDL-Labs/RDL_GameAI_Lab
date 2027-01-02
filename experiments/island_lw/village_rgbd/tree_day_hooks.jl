# The integrated village and the --landmarks comparison install these in a disposable copy.
function install_tree_day!(swap)
    anchor="mb_simulation && mb_observe!(mb_maps[a],landmarks[a],now;home=at_home,food=any(f->f[\"distance\"]<=1.25,moves[a][\"visible\"]))"
    swap(anchor,replace(anchor,"mb_observe!"=>"Main.tree_day_observe!"))
    anchor="cue_activation=mb_cue_activation(mb_maps[a],pool,moves[a],family,cue_H,s.threshold,now,cue_states[a];food_angle,ground=ground_continuity)"
    swap(anchor,"""tree_links=Main.tree_day_links!(mb_maps[a],landmarks[a],pool,moves[a],family,
                                        now,w.positions,stock)
                                    cue_activation=mb_cue_activation(mb_maps[a],pool,moves[a],family,
                                        cue_H,s.threshold,now,cue_states[a];food_angle,ground=ground_continuity,
                                        shape_links=tree_links)""")
    anchor="plan=choose_method!(s,candidates,source;observe_distribution=route_review)"
    swap(anchor,anchor*"\n                            Main.tree_day_choice!(a,now,family,candidates,plan)")
end
