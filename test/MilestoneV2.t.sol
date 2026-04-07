// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import {MilestoneV1} from "../src/Milestone.sol";
import {MilestoneV2} from "../src/MilestoneV2.sol";

contract MilestoneV2Test is Test {
    address proxy;

    address owner = makeAddr("owner");
    address client = makeAddr("client");
    address freelancer = makeAddr("freelancer");

    uint256 constant MILESTONES = 3;
    uint256 constant ETH_PER_MILESTONE = 1 ether;
    uint256 constant TOTAL_PAYMENT = MILESTONES * ETH_PER_MILESTONE;

    function setUp() public {
        // 1. Deploy V1 proxy (same as V1 test)
        proxy = Upgrades.deployUUPSProxy("Milestone.sol:MilestoneV1", abi.encodeCall(MilestoneV1.initialize, (owner)));

        // 2. Create a job on V1 BEFORE upgrading — this is the state we'll verify persists
        vm.deal(client, TOTAL_PAYMENT);
        vm.prank(client);
        MilestoneV1(proxy).createJob{value: TOTAL_PAYMENT}(freelancer, MILESTONES, ETH_PER_MILESTONE);

        // 3. Upgrade to V2
        vm.prank(owner);
        Upgrades.upgradeProxy(proxy, "MilestoneV2.sol:MilestoneV2", "", owner);
    }

    // ─── Storage Persistence ──────────────────────────────────────────

    function test_V1StatePersistedAfterUpgrade() public view {
        MilestoneV2 milestone = MilestoneV2(proxy);

        // jobCounter created in V1 must still be there
        assertEq(milestone.jobCounter(), 1);

        (
            uint256 id,
            address _client,
            address _freelancer,
            uint256 milestonesTotal,
            uint256 milestonesDone,
            uint256 ethPerMilestone,
            MilestoneV1.Status status
        ) = milestone.jobs(1);

        assertEq(id, 1);
        assertEq(_client, client);
        assertEq(_freelancer, freelancer);
        assertEq(milestonesTotal, MILESTONES);
        assertEq(milestonesDone, 0);
        assertEq(ethPerMilestone, ETH_PER_MILESTONE);
        assertEq(uint8(status), uint8(MilestoneV1.Status.Not_Completed));
    }

    function test_V2FunctionsStillWork() public {
        MilestoneV2 milestone = MilestoneV2(proxy);

        // tick on the job created in V1 — must still work post-upgrade
        vm.prank(freelancer);
        milestone.tickMilestone(1);

        (,,,, uint256 milestonesDone,,) = milestone.jobs(1);
        assertEq(milestonesDone, 1);
    }

    function test_CancelJob_RefundsClient() public {
        MilestoneV2 milestone = MilestoneV2(proxy);

        uint256 clientBalanceBefore = client.balance;

        vm.prank(client);
        milestone.cancelJob(1);

        assertTrue(milestone.jobCancelled(1));
        assertEq(client.balance, clientBalanceBefore + TOTAL_PAYMENT);
    }

    function test_CancelJob_RevertIf_NotClient() public {
        vm.prank(freelancer);
        vm.expectRevert(MilestoneV2.NotClient.selector);
        MilestoneV2(proxy).cancelJob(1);
    }

    function test_CancelJob_RevertIf_UnconfirmedMilestonesExist() public {
        MilestoneV2 milestone = MilestoneV2(proxy);

        vm.prank(freelancer);
        milestone.tickMilestone(1);

        vm.prank(client);
        vm.expectRevert(MilestoneV2.UnconfirmedMilestonesExist.selector);
        milestone.cancelJob(1);
    }

    function test_NonOwnerCannotUpgrade() public {
        address attacker = makeAddr("attacker");
        vm.prank(attacker);
        vm.expectRevert();
        Upgrades.upgradeProxy(proxy, "MilestoneV2.sol", "");
    }
}
