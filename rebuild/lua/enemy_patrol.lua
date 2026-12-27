-- DCS mission-editor tasks only; no scripted combat outcomes.
-- Injected inside the same scope as enemyAir.
function enemyAir.patrolTasks(enabled,x,z,altitude,speed)
    local function combo(tasks)
        for i,t in ipairs(tasks) do t.number=i;t.enabled=true;t.auto=false end
        return {id="ComboTask",params={tasks=tasks}}
    end
    local function roe(value)
        return {id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=value}}}}
    end
    if not enabled then
        return combo({}),combo({}),combo({})
    end
    local hold=AI.Option.Air.val.ROE.WEAPON_HOLD
    local open=AI.Option.Air.val.ROE.OPEN_FIRE
    local start=combo({roe(hold)})
    local patrol=combo({
        roe(open),
        -- EngageTargets is an en-route task; the orbit is the timed main
        -- task. Do not treat engagement as a second finite main task.
        {id="EngageTargets",params={targetTypes={"Air"},priority=0,maxDistEnabled=true,maxDist=30000}},
        {id="ControlledTask",params={
            task={id="Orbit",params={pattern="Circle",point={x=x,y=z},altitude=altitude,speed=speed}},
            stopCondition={duration=600}}}
    })
    local finish=combo({roe(hold)})
    return start,patrol,finish
end

-- Native DCS group task against a positively detected game group.
-- No scripted damage or fabricated weapon release.
function enemyAir.strikeTasks(groupId)
    local function roe(value)
        return {number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=value}}}}
    end
    local hold={id="ComboTask",params={tasks={roe(AI.Option.Air.val.ROE.WEAPON_HOLD)}}}
    local engage={id="ComboTask",params={tasks={
        roe(AI.Option.Air.val.ROE.OPEN_FIRE),
        {number=2,enabled=true,auto=false,id="AttackGroup",params={groupId=groupId}}}}}
    return hold,engage,hold
end

function enemyAir.openingTasks(site)
    local start,work,finish=enemyAir.strikeTasks(0)
    work.params.tasks[2]={number=2,enabled=true,auto=false,id="Bombing",params={
        point={x=site.x,y=site.z},weaponType=Weapon and Weapon.flag and Weapon.flag.CruiseMissile,
        expend=AI.Task and AI.Task.WeaponExpend and AI.Task.WeaponExpend.ALL or "All",attackQty=1,attackQtyLimit=true}}
    return start,work,finish
end
