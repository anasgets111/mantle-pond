-- The failed reload's text, or `""`. Gate on this, not `is_rescue`, so a refused lock also surfaces.
return mantle.rescue:map(function(rescue)
    return (rescue and rescue.error_log) or ""
end)
