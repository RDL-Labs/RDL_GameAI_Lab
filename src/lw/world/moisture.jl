module Moisture

# Local game scale. One dose unit is one second spread in still air.
# Full heat is the existing branch drying reference. Sun and wind apply
# to exposed material; a covered cold pile receives no dose on its own.
const DRYING = (air=1, sun=2, wind=1, heat=4)
# Provisional visual bands. A slight residual can look dry; a visibly
# saturated bundle is separated only at fine resolution. Both bounds include equality.
const SIGHT = (dry_upper=.05, wet_lower=2/3)

struct Load
    capacity::Float64
    initial::Float64
    dose_per_unit::Int
    function Load(capacity, initial, dose_per_unit::Int)
        isfinite(capacity) && 0 < capacity && 0 <= initial <= capacity && dose_per_unit > 0 ||
            throw(ArgumentError("invalid water load"))
        new(capacity, initial, dose_per_unit)
    end
end

function exposure(seconds::Int; heat=0, sun::Bool=false, wind::Bool=false)
    seconds >= 0 && heat >= 0 || throw(ArgumentError("negative drying exposure"))
    rate = heat > 0 ? DRYING.heat : DRYING.air + DRYING.sun*sun + DRYING.wind*wind
    Base.checked_mul(seconds,rate)
end

required(load::Load) = ceil(Int,load.initial * load.dose_per_unit)

# Integrate from a fixed load and the cumulative exposure. No rounding of
# partly lost units per step and no repeated changes on observation.
function project(load::Load, dose::Int)
    dose >= 0 || throw(ArgumentError("negative drying dose"))
    remaining = max(0,required(load)-dose)
    retained = remaining == 0 ? 0. : max(0.,load.initial - dose/load.dose_per_unit)
    (;remaining, retained, evaporated=load.initial-retained, fraction=retained/load.capacity)
end

function appearance(fraction, rho)
    0 <= fraction <= 1 || throw(ArgumentError("moisture fraction"))
    rho in (:coarse,:medium,:fine) || throw(ArgumentError("moisture resolution"))
    rho == :coarse && return nothing
    fraction <= SIGHT.dry_upper && return :dry
    rho == :fine && fraction >= SIGHT.wet_lower ? :wet : :damp
end

end
