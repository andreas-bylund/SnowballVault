local ADDON, ns = ...
local W = ns.W or {}; ns.W = W

-- Line chart: one or more series over time, with a grid, axis labels, an optional fill and a hover read-out.
--
-- local c = W.Chart(parent, opts)
--   opts.formatValue(v)  text for a value (axis labels and hover); default tostring
--   opts.formatTime(t, span)  text for a time (axis labels and hover); default date("%d %b") / "%H:%M" for short spans
--   opts.emptyText       shown when there is nothing to draw
-- c:SetData(series, from, to)
--   series = { { label = "Main", color = { r, g, b }, points = { { t, v }, ... } }, ... }   points sorted on t
--   color may be a theme role ("title") or nil (= "title"). With one series the area under the line is filled.
--   from, to: the time span of the x axis (default: first and last point).
-- c:Redraw() draws again (done by itself when the size changes).
-- c:ValuesAt(t) -> { { label, value, color }, ... }: every series' value at time t (the hover uses it).
-- The chart is a W.Panel with the role "plot"; anchor and size it like any frame.

local PAD_LEFT, PAD_RIGHT, PAD_TOP, PAD_BOTTOM = 62, 12, 10, 20
local GRID_Y, GRID_X = 4, 5
local FILL_STEP = 3

local function color(c)
  if type(c) == "table" then return c[1], c[2], c[3] end
  local t = W.ThemeColor(c or "title")
  return t[1], t[2], t[3]
end

local function defaultTime(t, span)
  if not date then return tostring(t) end
  t = math.floor(t)
  if span and span <= 2 * 86400 then return date("%H:%M", t) end
  return date("%d %b", t)
end

-- A value on the line between the two points around t (the first/last value outside them).
local function interpolate(points, t)
  local n = #points
  if n == 0 then return nil end
  if t <= points[1][1] then return points[1][2] end
  if t >= points[n][1] then return points[n][2] end
  local lo, hi = 1, n
  while hi - lo > 1 do
    local mid = math.floor((lo + hi) / 2)
    if points[mid][1] <= t then lo = mid else hi = mid end
  end
  local a, b = points[lo], points[hi]
  if b[1] == a[1] then return b[2] end
  return a[2] + (b[2] - a[2]) * (t - a[1]) / (b[1] - a[1])
end
W.ChartInterpolate = interpolate

-- Round axis limits: lo/hi widened a little so the line never touches the frame.
local function limits(lo, hi)
  if lo == hi then
    local pad = math.max(math.abs(lo) * 0.05, 1)
    return lo - pad, hi + pad
  end
  local pad = (hi - lo) * 0.08
  local low = lo - pad
  if lo >= 0 and low < 0 then low = 0 end
  return low, hi + pad
end

function W.Chart(parent, opts)
  opts = opts or {}
  local c = W.Panel(parent, "plot")
  c.opts = opts
  c.series = {}
  local plot = CreateFrame("Frame", nil, c)
  plot:SetPoint("TOPLEFT", PAD_LEFT, -PAD_TOP)
  plot:SetPoint("BOTTOMRIGHT", -PAD_RIGHT, PAD_BOTTOM)
  c.plot = plot

  c.empty = W.Label(c, opts.emptyText or "", "GameFontHighlight", "muted", "CENTER")
  c.empty:SetPoint("LEFT", 20, 0); c.empty:SetPoint("RIGHT", -20, 0)

  -- pools: everything is reused between redraws
  local pools = { line = {}, fill = {}, grid = {}, label = {} }
  local used = { line = 0, fill = 0, grid = 0, label = 0 }
  c.used = used
  local function take(kind)
    used[kind] = used[kind] + 1
    local o = pools[kind][used[kind]]
    if not o then
      if kind == "line" then
        o = plot:CreateLine(nil, "ARTWORK")
        if o.SetThickness then o:SetThickness(1.6) end
      elseif kind == "fill" then
        o = plot:CreateTexture(nil, "BACKGROUND")
      elseif kind == "grid" then
        o = plot:CreateTexture(nil, "BORDER")
      else
        o = W.Label(c, "", "GameFontHighlightSmall", "dim")
      end
      pools[kind][used[kind]] = o
    end
    o:Show()
    return o
  end
  local function reset()
    for kind, pool in pairs(pools) do
      for _, o in ipairs(pool) do o:Hide() end
      used[kind] = 0
    end
  end

  function c:SetData(series, from, to)
    self.series = series or {}
    self.from, self.to = from, to
    self:Redraw()
  end

  function c:ValuesAt(t)
    local out = {}
    for _, s in ipairs(self.series) do
      local v = interpolate(s.points or {}, t)
      if v then out[#out + 1] = { label = s.label, value = v, color = s.color } end
    end
    return out
  end

  local fmtV = function(v) return (opts.formatValue or tostring)(v) end
  local fmtT = function(t, span) return (opts.formatTime or defaultTime)(t, span) end

  function c:Redraw()
    reset()
    self.drawn = nil
    local w, h = plot:GetWidth() or 0, plot:GetHeight() or 0
    local lo, hi, t0, t1
    for _, s in ipairs(self.series) do
      for _, p in ipairs(s.points or {}) do
        if not lo or p[2] < lo then lo = p[2] end
        if not hi or p[2] > hi then hi = p[2] end
        if not t0 or p[1] < t0 then t0 = p[1] end
        if not t1 or p[1] > t1 then t1 = p[1] end
      end
    end
    t0, t1 = self.from or t0, self.to or t1
    if not lo or not t0 or t1 <= t0 or w < 20 or h < 20 then
      self.empty:SetShown(lo == nil)
      return
    end
    self.empty:Hide()
    local low, high = limits(lo, hi)
    local span = t1 - t0
    local function X(t) return (t - t0) / span * w end
    local function Y(v) return (v - low) / (high - low) * h end
    self.drawn = { t0 = t0, t1 = t1, low = low, high = high, w = w, h = h }

    local g = W.ThemeColor("dim")
    for i = 0, GRID_Y do
      local y = h * i / GRID_Y
      local line = take("grid")
      line:ClearAllPoints()
      line:SetColorTexture(g[1], g[2], g[3], i == 0 and 0.35 or 0.12)
      line:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, y)
      line:SetPoint("BOTTOMRIGHT", plot, "BOTTOMRIGHT", 0, y)
      line:SetHeight(1)
      local label = take("label")
      label:ClearAllPoints()
      label:SetPoint("RIGHT", plot, "BOTTOMLEFT", -6, y)
      label:SetJustifyH("RIGHT")
      label:SetText(fmtV(low + (high - low) * i / GRID_Y))
    end
    for i = 0, GRID_X do
      local label = take("label")
      label:ClearAllPoints()
      local x = w * i / GRID_X
      if i == 0 then label:SetPoint("TOPLEFT", plot, "BOTTOMLEFT", x, -5); label:SetJustifyH("LEFT")
      elseif i == GRID_X then label:SetPoint("TOPRIGHT", plot, "BOTTOMLEFT", x, -5); label:SetJustifyH("RIGHT")
      else label:SetPoint("TOP", plot, "BOTTOMLEFT", x, -5); label:SetJustifyH("CENTER") end
      label:SetText(fmtT(t0 + span * i / GRID_X, span))
    end

    for _, s in ipairs(self.series) do
      local r, gg, b = color(s.color)
      local pts = s.points or {}
      if #self.series == 1 and #pts > 0 then
        for x = 0, w - 1, FILL_STEP do
          local v = interpolate(pts, t0 + (x + FILL_STEP / 2) / w * span)
          local fill = take("fill")
          fill:ClearAllPoints()
          fill:SetColorTexture(r, gg, b, 0.13)
          fill:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, 0)
          fill:SetSize(FILL_STEP, math.max(1, Y(v)))
        end
      end
      local px, py
      for _, p in ipairs(pts) do
        if p[1] >= t0 and p[1] <= t1 then
          local x, y = X(p[1]), Y(p[2])
          if px and (x ~= px or y ~= py) then
            local line = take("line")
            line:SetColorTexture(r, gg, b, 1)
            line:SetStartPoint("BOTTOMLEFT", plot, px, py)
            line:SetEndPoint("BOTTOMLEFT", plot, x, y)
          end
          px, py = x, y
        end
      end
    end
  end

  -- hover: a vertical marker and a tooltip with the time and every series' value there
  local cursor = plot:CreateTexture(nil, "OVERLAY")
  cursor:SetWidth(1)
  cursor:Hide()
  c.cursor = cursor
  function c:Hover(x)
    local d = self.drawn
    if not d or not x or x < 0 or x > d.w then
      cursor:Hide()
      if GameTooltip then GameTooltip:Hide() end
      return nil
    end
    local t = d.t0 + x / d.w * (d.t1 - d.t0)
    local tc = W.ThemeColor("text")
    cursor:ClearAllPoints()
    cursor:SetColorTexture(tc[1], tc[2], tc[3], 0.45)
    cursor:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, 0)
    cursor:SetHeight(d.h)
    cursor:Show()
    local values = self:ValuesAt(t)
    if GameTooltip then
      GameTooltip:SetOwner(plot, "ANCHOR_CURSOR")
      GameTooltip:AddLine(date and date("%a %d %b %H:%M", t) or tostring(t), 1, 0.82, 0.25)
      for _, v in ipairs(values) do
        local r, gg, b = color(v.color)
        if #values > 1 and v.label then GameTooltip:AddDoubleLine(v.label, fmtV(v.value), r, gg, b, 1, 1, 1)
        else GameTooltip:AddLine(fmtV(v.value), 1, 1, 1) end
      end
      GameTooltip:Show()
    end
    return t, values
  end
  plot:EnableMouse(true)
  local lastX
  plot:SetScript("OnEnter", function(self)
    lastX = nil
    self:SetScript("OnUpdate", function()
      local scale = (self.GetEffectiveScale and self:GetEffectiveScale()) or 1
      local x = (GetCursorPosition()) / scale - (self:GetLeft() or 0)
      if x ~= lastX then lastX = x; c:Hover(x) end
    end)
  end)
  plot:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    c:Hover(nil)
  end)
  plot:SetScript("OnSizeChanged", function() c:Redraw() end)
  W.OnThemeChange(function() if c.drawn then c:Redraw() end end)
  return c
end
