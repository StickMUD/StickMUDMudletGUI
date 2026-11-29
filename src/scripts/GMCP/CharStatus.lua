if GUI.mobile then
    function CharStatus() end
    return
end
-- Initialize status display to default/empty state
function InitializeStatus()
    local pillCSS = GUI.MoneyPillCSS or "background-color: #222230; border: 1px solid #32323f; border-radius: 10px; margin: 2px 4px;"
    if GUI.BoxGold then
        GUI.BoxGold:echo(string.format([[<center><span style="%s">&nbsp;<font size="3" color="#888">💰</font>&nbsp;<font size="3" color="white"><b>-</b></font>&nbsp;</span></center>]], pillCSS))
    end
    if GUI.BoxBank then
        GUI.BoxBank:echo(string.format([[<center><span style="%s">&nbsp;<font size="3" color="#888">🏦</font>&nbsp;<font size="3" color="white"><b>-</b></font>&nbsp;</span></center>]], pillCSS))
    end
end

function CharStatus()
    -- Check if GMCP Char.Status data is available
    if not gmcp or not gmcp.Char or not gmcp.Char.Status then
        InitializeStatus()
        return
    end

    local gold = gmcp.Char.Status.gold or "?"
    local bank = gmcp.Char.Status.bank or "?"
    local pillCSS = GUI.MoneyPillCSS or "background-color: #222230; border: 1px solid #32323f; border-radius: 10px; margin: 2px 4px;"

    GUI.BoxGold:echo(
        string.format([[<center><span style="%s">&nbsp;<font size="3" color="#888">💰</font>&nbsp;<font size="3" color="white"><b>%s</b></font>&nbsp;</span></center>]], pillCSS, gold))
    GUI.BoxBank:echo(
        string.format([[<center><span style="%s">&nbsp;<font size="3" color="#888">🏦</font>&nbsp;<font size="3" color="white"><b>%s</b></font>&nbsp;</span></center>]], pillCSS, bank))

    -- Enemy health now handled in CharVitals (updates every heartbeat)

    local char_status = {
        "brave", "pkable", "poisoned", "confused", "hallucinating", "drunk",
        "hunger", "thirst", "invis", "frog", "summonable", "rest"
    }

    local state

    for i = 1, 12 do
        state = gmcp.Char.Status[char_status[i]]

        GUI["Box" .. char_status[i] .. "CSS"] = CSSMan.new(
                                                    GUI.BoxRightCSS:getCSS())

        if char_status[i] == "rest" then
            if state == "Yes" then
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,255,100)")
            else
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,0,0)")
            end
        elseif char_status[i] == "invis" then
            if state == "Yes" then
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,255,100)")
            else
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,0,0)")
            end
        elseif char_status[i] == "frog" then
            if state == "Yes" then
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,255,100)")
            else
                GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                          "rgba(0,0,0,0)")
            end
        elseif state == "Yes" then
            GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                      "rgba(255,0,0,100)")
        else
            GUI["Box" .. char_status[i] .. "CSS"]:set("background-color",
                                                      "rgba(0,0,0,0)")
        end

        local labelName = "GUI.Box" .. firstToUpper(char_status[i])
        local cssValue = GUI["Box" .. char_status[i] .. "CSS"]:getCSS()
        GUI["Box" .. firstToUpper(char_status[i])]:setStyleSheet(cssValue)
        -- Store the current background for hover restoration
        GUI.IconBackgrounds[labelName] = cssValue
    end

    local icons = {
        "amulet", "armour", "belt", "boots", "bracers", "cloak", "gloves",
        "helmet", "leggings", "mask", "necklace", "ring", "ring2", "shield",
        "shoulders"
    }
    local icon_names = {
        "amulet", "armour", "belt", "boots", "bracers", "cloak", "gloves",
        "helmet", "leggings", "mask", "necklace", "ring", "ring 2", "shield",
        "shoulders"
    }
    local header_icons = {
        "001-amulet.png", "006-armour.png", "005-belt.png", "007-boots.png",
        "002-gauntlet.png", "008-cloak.png", "004-gauntlet-2.png",
        "009-helmet.png", "053-armor.png", "054-mask.png", "010-necklace.png",
        "012-magic-ring-1.png", "011-magic-ring.png", "013-knight.png",
        "014-body-armor.png"
    }
    local item

    for i = 1, 15 do
        item = gmcp.Char.Status[icons[i]]
        local icon_value = header_icons[i]

        GUI["Box" .. icons[i] .. "CSS"] = CSSMan.new(GUI.BoxHeaderCSS:getCSS())

        if item == "Yes" then
            GUI["Box" .. icons[i] .. "CSS"]:set("background-color",
                                                "rgba(0,0,255,100)")
        elseif item == "Damaged" then
            GUI["Box" .. icons[i] .. "CSS"]:set("background-color",
                                                "rgba(255,0,0,100)")
        else
            GUI["Box" .. icons[i] .. "CSS"]:set("background-color",
                                                "rgba(0,0,0,0)")
        end

        local labelName = "GUI.Box" .. firstToUpper(icons[i])
        local cssValue = GUI["Box" .. icons[i] .. "CSS"]:getCSS()
        GUI["Box" .. firstToUpper(icons[i])]:setStyleSheet(cssValue)
        -- Store the current background for hover restoration
        GUI.IconBackgrounds[labelName] = cssValue
    end

    -- Update incentive data if available
    UpdateIncentiveFromStatus()
end

-- Function to update incentive display from Char.Status GMCP data
function UpdateIncentiveFromStatus()
    if not gmcp or not gmcp.Char or not gmcp.Char.Status then
        return
    end
    
    local status = gmcp.Char.Status
    
    -- Only update if we have incentive data
    if status.incentive_eligible == nil then
        return
    end
    
    -- Update GUI.IncentiveData with GMCP values
    if GUI.IncentiveData then
        GUI.IncentiveData.active = status.incentive_active or "No"
        GUI.IncentiveData.eligible = status.incentive_eligible or "No"
        GUI.IncentiveData.all_complete = status.incentive_all_complete or "No"
        GUI.IncentiveData.base_complete = status.incentive_base_complete or "No"
        GUI.IncentiveData.base_progress = tonumber(status.incentive_base_progress) or 0
        GUI.IncentiveData.m1_complete = status.incentive_m1_complete or "No"
        GUI.IncentiveData.m1_progress = tonumber(status.incentive_m1_progress) or 0
        GUI.IncentiveData.m2_complete = status.incentive_m2_complete or "No"
        GUI.IncentiveData.m2_progress = tonumber(status.incentive_m2_progress) or 0
        GUI.IncentiveData.m3_complete = status.incentive_m3_complete or "No"
        GUI.IncentiveData.m3_progress = tonumber(status.incentive_m3_progress) or 0
        GUI.IncentiveData.next_milestone = tonumber(status.incentive_next_milestone) or 0
        GUI.IncentiveData.time_remaining = tonumber(status.incentive_time_remaining) or 0
        
        -- Refresh the display
        if RefreshIncentiveDisplay then
            RefreshIncentiveDisplay()
        end
    end
end
