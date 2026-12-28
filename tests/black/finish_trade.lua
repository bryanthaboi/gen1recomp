-- Once both transfers finish each console can return to the party list
-- on a different frame. Stop pressing B on each as soon as its exit
-- prompt opens. Continuing to press it cancels that prompt.
return function()
  local accepted = {}
  for _ = 1,160 do
    for i = 1,2 do
      if not accepted[i] then
        T(0,c.BLACK_DETAILS)
        if core:inspect():find("trade will be ended",1,true) then
          F(44)
          tap(184,60)
          accepted[i] = true
        else
          P("B",4,12)
        end
      end
      swap()
    end
    if accepted[1] and accepted[2] then return end
  end
  for i = 1,2 do D("^text");S("exit-"..i);swap() end
  error("missing trade exit prompt")
end
