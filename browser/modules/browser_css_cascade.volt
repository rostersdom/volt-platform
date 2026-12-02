use css

const WEB_SOURCE_ORDER_STRIDE: i64 = 8192
const WEB_VALUE_UNSET: i64 = -9223372036854775807
const WEB_VALUE_INITIAL: i64 = WEB_VALUE_UNSET + 1
const WEB_VALUE_INHERIT: i64 = WEB_VALUE_UNSET + 2
const WEB_VALUE_REVERT: i64 = WEB_VALUE_INHERIT + 1
const WEB_VALUE_REVERT_LAYER: i64 = WEB_VALUE_INHERIT + 2

struct WebRollback:
    ceiling: i64
    skip_inline: bool
    set: bool

fn web_rank_tier(rank: i64) -> i64:
    return rank / WEB_SOURCE_ORDER_STRIDE / CSS_CASCADE_TIER_STRIDE

unsafe fn web_rollback_allows(limit: ptr<WebRollback>, rank: i64) -> bool:
    let weight: i64 = rank / WEB_SOURCE_ORDER_STRIDE
    return not ((limit.set and weight >= limit.ceiling) or (limit.skip_inline and web_rank_tier(rank) == 2))

# Returns false when rollback at the UA origin means unset instead of looking lower.
unsafe fn web_rollback_cutoff(limit: ptr<WebRollback>, rank: i64, value: i64) -> bool:
    let tier: i64 = web_rank_tier(rank)
    limit.set = true
    if value == WEB_VALUE_REVERT:
        if tier == 0 or tier == 5: return false
        limit.ceiling = CSS_CASCADE_TIER_STRIDE
        return true
    if tier == 2 or tier == 4:
        # Important style attributes skip their normal counterpart but keep author !important rules.
        limit.skip_inline = true
        limit.ceiling = tier * CSS_CASCADE_TIER_STRIDE
        return true
    let order: i64 = (rank / WEB_SOURCE_ORDER_STRIDE % CSS_CASCADE_TIER_STRIDE) / CSS_SPECIFICITY_STRIDE
    if tier >= 3: order = CSS_LAYER_LIMIT + 1 - order
    let origin: i64 = 0
    if tier == 1 or tier == 3: origin = CSS_CASCADE_TIER_STRIDE
    # A named or implicit layer spans both its normal and important positions.
    limit.ceiling = origin + order * CSS_SPECIFICITY_STRIDE
    return true
