# 暫定固定: emoji-inspired geometry for a local communication prototype. The
# caller explicitly supplies a public face; no body requirement, intent, private
# vocabulary, MB or cause is read to choose one. This file does not enable a
# normal-loop behavior. Communication-expression integration is default OFF.
# Style names and emoji are author/observer-display metadata, never perception.
# Replace these authored shapes and sensory approximations with richer public
# animation/sensing evidence later; they do not claim learned emotion categories.
const COMMUNICATION_FACE_FEATURES=(
    :brow_raise,:brow_knit,:eye_open,:mouth_curve,:mouth_open,:cheek_raise)
const COMMUNICATION_FACE_PROTOTYPES=(
    neutral=(0.,0.,.5,0.,0.,0.),
    smile=(0.,0.,.4,.9,.15,.8),
    puzzled=(.45,.55,.55,-.2,.1,0.),
    skeptical=(.75,.35,.3,-.35,0.,.05),
    surprise=(.95,0.,1.,0.,.95,0.),
    worried=(.45,.8,.65,-.65,.05,0.),
    angry=(-.65,.95,.35,-.65,.15,.15),
    strained=(-.25,.8,.15,-.4,.55,.65),
    sleepy=(-.3,.05,.05,-.05,.15,0.))
const COMMUNICATION_FACE_DISPLAY=(neutral="😐",smile="🙂",puzzled="😕",
    skeptical="🤨",surprise="😮",worried="😟",angry="😠",strained="😣",sleepy="😪")

# 暫定固定 sensory settings: dimensionless geometry except distance_scale in
# world length units. At distance_scale=2 the physical detail factor is 1/2;
# it approaches zero with distance even at rho=1. rho_base=.25 retains coarse
# geometry at low rho, not an interpretation. >= includes each visibility edge.
# Feature thresholds describe spatial detail, not certainty about a private state.
# Quantization reuses the existing visual appearance precision (4 and 8 steps).
# The front-face projected area is max(0,cos(face viewing angle)): a side/back
# view supplies no frontal geometry. This is physical view loss, not a decision
# threshold or a shortcut to an emotion; it cannot be recovered by high rho.
const COMMUNICATION_FACE_RULES=(distance_scale=2.,rho_base=.25,
    coarse_threshold=.12,coarse_steps=BODY_APPEARANCE_RULES.near_steps,
    maximum_steps=BODY_APPEARANCE_RULES.attended_steps,
    feature_thresholds=(.65,.65,.50,.40,.50,.70))

function configured_communication_face_style(style)
    style isa Union{Symbol,AbstractString} || throw(ArgumentError("face style must be a symbol or string"))
    style_key=Symbol(style)
    hasproperty(COMMUNICATION_FACE_PROTOTYPES,style_key) || throw(ArgumentError("unknown public face style"))
    style_key
end

"""Author a public six-component face. Style and intensity are not returned."""
function configured_communication_face(style;intensity=1.)
    intensity isa Real && !(intensity isa Bool) && isfinite(intensity) && 0<=intensity<=1 ||
        throw(ArgumentError("face intensity must be finite and in [0,1]"))
    style_key=configured_communication_face_style(style)
    baseline=COMMUNICATION_FACE_PROTOTYPES.neutral
    prototype=getproperty(COMMUNICATION_FACE_PROTOTYPES,style_key)
    NamedTuple{COMMUNICATION_FACE_FEATURES}(ntuple(index->
        baseline[index]+Float64(intensity)*(prototype[index]-baseline[index]),
        length(COMMUNICATION_FACE_FEATURES)))
end

"""Author/observer display only; never feed emoji or this style key to an actor."""
configured_communication_face_display(style)=
    getproperty(COMMUNICATION_FACE_DISPLAY,configured_communication_face_style(style))

function configured_communication_face_validate(face)
    face isa NamedTuple && keys(face)==COMMUNICATION_FACE_FEATURES ||
        throw(ArgumentError("public face must contain exactly the six numerical geometry features"))
    for (feature_index,feature_value) in enumerate(values(face))
        lower=COMMUNICATION_FACE_FEATURES[feature_index] in (:brow_raise,:mouth_curve) ? -1. : 0.
        feature_value isa Real && !(feature_value isa Bool) && isfinite(feature_value) && lower<=feature_value<=1 ||
            throw(ArgumentError("public face feature is not finite normalized geometry"))
    end
    face
end

"""
Observe public facial geometry through the existing social-sight gates.

`rho` is a finite number in [0,1], unlike social_sight's legacy coarse/fine
string. Low rho may reveal only a coarse departure from neutral geometry;
high rho cannot undo physical distance, off-axis viewing, darkness or occlusion.
When `yaw` is a dictionary, the subject's heading supplies public face orientation.
For scalar observer yaw, supply `subject_yaw`; missing orientation leaves facial
geometry unknown. An explicit `subject_yaw` can also supply a public head heading
instead of the dictionary's body heading. Nothing turns either actor automatically.
`shape_deviation` is a measured geometric departure, not a temporal change,
emotion, semantic interpretation, private cause or confidence that a claim is true.
Every unavailable feature is `nothing`; unseen/unresolved is never neutral.
"""
function configured_communication_face_observe(w,observer,subject,yaw,now,face;
        rho=0.,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing,subject_yaw=nothing)
    configured_communication_face_validate(face)
    rho isa Real && !(rho isa Bool) && isfinite(rho) && 0<=rho<=1 ||
        throw(ArgumentError("communication face rho must be finite and in [0,1]"))
    illumination isa Real && !(illumination isa Bool) && isfinite(illumination) && 0<=illumination<=1 ||
        throw(ArgumentError("face illumination must be finite and in [0,1]"))
    observer in IDS && subject in IDS && observer!=subject ||
        throw(ArgumentError("face observation needs distinct known actors"))
    now isa Integer && !(now isa Bool) && now>=0 ||
        throw(ArgumentError("face observation time must be nonnegative integer microseconds"))
    heading=yaw isa AbstractDict ? yaw[observer] : yaw
    heading isa Real && !(heading isa Bool) && isfinite(heading) ||
        throw(ArgumentError("face observation heading must be finite"))
    face_heading=subject_yaw===nothing ?
        (yaw isa AbstractDict ? get(yaw,subject,nothing) : nothing) : subject_yaw
    face_heading===nothing || (face_heading isa Real && !(face_heading isa Bool) && isfinite(face_heading)) ||
        throw(ArgumentError("subject face heading must be finite or unknown"))
    observer_position=w.positions[observer];subject_position=w.positions[subject]
    all(point->length(point)==2 && all(coordinate->coordinate isa Real &&
        !(coordinate isa Bool) && isfinite(coordinate),point),(observer_position,subject_position)) ||
        throw(ArgumentError("face observation positions must be finite 2-D geometry"))
    dx=subject_position[1]-observer_position[1]
    dz=subject_position[2]-observer_position[2]
    distance=hypot(dx,dz)
    isfinite(distance) || throw(ArgumentError("face observation separation must be finite"))

    # social_sight is used only for geometric peer coverage. Suppress its legacy
    # body-derived expression emission; discard unrelated appearance fields.
    # Nothing from body appearance influences this projected observation.
    gate_expressions=Dict(subject=>(calm=0.,distress=0.,fear=0.,fatigue=nothing))
    gate_observation=social_sight(w,observer,heading,now;visual_obstacles,
        illumination,lighting,peer_ids=(subject,),max_peers=1,expressions=gate_expressions)
    missing_features=NamedTuple{COMMUNICATION_FACE_FEATURES}(
        ntuple(_->nothing,length(COMMUNICATION_FACE_FEATURES)))
    observation=D("observer"=>observer,"subject"=>subject,
        "source"=>"communication-face:$now:$observer:$subject:rho=$(Float64(rho))",
        "capture_us"=>Int(now),"rho"=>Float64(rho),"visible"=>false,
        "status"=>"unseen","features"=>missing_features,"shape_deviation"=>nothing,
        "range_lower"=>nothing,"range_upper"=>nothing,"angle"=>nothing,
        "face_facing"=>nothing,"effective_resolution"=>nothing)
    isempty(gate_observation["peers"]) && return observation

    peer_observation=only(gate_observation["peers"])
    heading_sine,heading_cosine=sincosd(heading)
    forward=dx*heading_sine+dz*heading_cosine
    right=dx*heading_cosine-dz*heading_sine
    bearing=distance==0 ? 0. : atand(right,forward)
    rules=COMMUNICATION_FACE_RULES
    physical_detail=inv(1+(distance/rules.distance_scale)^2)
    angular_detail=max(0.,cosd(bearing))
    # World-side orientation is public geometry, as in peer_identity_observe!.
    # A coincident viewpoint has no defined viewing direction. Unknown heading
    # must not silently assume a frontal face, even when the peer is visible.
    face_facing=face_heading===nothing || distance==0 ? nothing :
        clamp((-dx*sind(face_heading)-dz*cosd(face_heading))/distance,0.,1.)
    light_detail=local_illumination(lighting,subject_position,illumination)
    resolution=face_facing===nothing ? 0. : physical_detail*angular_detail*face_facing*
        light_detail*(rules.rho_base+(1-rules.rho_base)*Float64(rho))
    steps=max(1,round(Int,rules.maximum_steps*resolution))
    measured_features=NamedTuple{COMMUNICATION_FACE_FEATURES}(ntuple(feature_index->
        resolution>=rules.feature_thresholds[feature_index] ?
            round(steps*face[feature_index])/steps : nothing,
        length(COMMUNICATION_FACE_FEATURES)))
    has_detail=any(feature_value->feature_value!==nothing,values(measured_features))
    has_coarse=resolution>=rules.coarse_threshold
    baseline=COMMUNICATION_FACE_PROTOTYPES.neutral
    geometric_deviation=has_coarse ? round(rules.coarse_steps*
        maximum(abs(face[index]-baseline[index]) for index in eachindex(baseline)))/rules.coarse_steps : nothing
    observation["visible"]=true
    observation["status"]=has_detail ? "detail" : has_coarse ? "coarse" : "unresolved"
    observation["features"]=measured_features
    observation["shape_deviation"]=geometric_deviation
    observation["range_lower"]=peer_observation["range_lower"]
    observation["range_upper"]=peer_observation["range_upper"]
    observation["angle"]=peer_observation["angle"]
    observation["face_facing"]=face_facing
    observation["effective_resolution"]=face_facing===nothing ? nothing : resolution
    observation
end
