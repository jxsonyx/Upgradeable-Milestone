// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import {MilestoneV1} from "../src/Milestone.sol";

contract MilestoneV1Test is Test {
    MilestoneV1 public milestone;
    address proxy;

    address owner = makeAddr("owner");
    address client = makeAddr("client");
    address freelancer = makeAddr("freelancer");

    uint256 constant MILESTONES = 3;
    uint256 constant ETH_PER_MILESTONE = 1 ether;
    uint256 constant TOTAL_PAYMENT = MILESTONES * ETH_PER_MILESTONE;

    function setUp() public {
        proxy = Upgrades.deployUUPSProxy("Milestone.sol:MilestoneV1", abi.encodeCall(MilestoneV1.initialize, (owner)));
        milestone = MilestoneV1(proxy);
    }

    // ─── Initialization ───────────────────────────────────────────────

    function test_InitializesCorrectly() public view {
        assertEq(milestone.jobCounter(), 0);
    }

    function test_CannotReinitialize() public {
        vm.expectRevert();
        milestone.initialize(owner);
    }

    // ─── createJob ────────────────────────────────────────────────────

    function test_CreateJob() public {
        vm.deal(client, TOTAL_PAYMENT);
        vm.prank(client);
        uint256 jobId = milestone.createJob{value: TOTAL_PAYMENT}(freelancer, MILESTONES, ETH_PER_MILESTONE);

        assertEq(jobId, 1);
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

    function test_CreateJob_RevertIf_UnderfundedOrOverfunded() public {
        vm.deal(client, 10 ether);
        vm.startPrank(client);

        vm.expectRevert("Must fund full contract upfront");
        milestone.createJob{value: 1 ether}(freelancer, MILESTONES, ETH_PER_MILESTONE);

        vm.expectRevert("Must fund full contract upfront");
        milestone.createJob{value: 10 ether}(freelancer, MILESTONES, ETH_PER_MILESTONE);

        vm.stopPrank();
    }

    // ─── tickMilestone ────────────────────────────────────────────────

    function test_TickMilestone() public {
        _createJob();

        vm.prank(freelancer);
        milestone.tickMilestone(1);

        (,,,, uint256 milestonesDone,,) = milestone.jobs(1);
        assertEq(milestonesDone, 1);
    }

    function test_TickMilestone_RevertIf_NotFreelancer() public {
        _createJob();

        vm.prank(client);
        vm.expectRevert("Only freelancer can mark milestone");
        milestone.tickMilestone(1);
    }

    function test_TickMilestone_RevertIf_JobCompleted() public {
        _createJob();
        _completeAllMilestones();

        vm.prank(freelancer);
        vm.expectRevert("Job completed");
        milestone.tickMilestone(1);
    }

    function test_TickMilestone_RevertIf_AllMilestonesDone() public {
        _createJob();

        // tick all without confirming
        for (uint256 i = 0; i < MILESTONES; i++) {
            vm.prank(freelancer);
            milestone.tickMilestone(1);
        }

        vm.prank(freelancer);
        vm.expectRevert("All milestones already done");
        milestone.tickMilestone(1);
    }

    // ─── confirmMilestone ─────────────────────────────────────────────

    function test_ConfirmMilestone_TransfersFunds() public {
        _createJob();

        vm.prank(freelancer);
        milestone.tickMilestone(1);

        uint256 balanceBefore = freelancer.balance;

        vm.prank(client);
        milestone.confirmMilestone(1);

        assertEq(freelancer.balance, balanceBefore + ETH_PER_MILESTONE);
    }

    function test_ConfirmMilestone_RevertIf_NotClient() public {
        _createJob();

        vm.prank(freelancer);
        milestone.tickMilestone(1);

        vm.prank(freelancer);
        vm.expectRevert("Only client can confirm");
        milestone.confirmMilestone(1);
    }

    function test_ConfirmMilestone_RevertIf_NoMilestoneTicked() public {
        _createJob();

        vm.prank(client);
        vm.expectRevert("No milestone to confirm");
        milestone.confirmMilestone(1);
    }

    function test_ConfirmMilestone_CompletesJobOnLastMilestone() public {
        _createJob();
        _completeAllMilestones();

        (,,,,,, MilestoneV1.Status status) = milestone.jobs(1);
        assertEq(uint8(status), uint8(MilestoneV1.Status.Completed));
    }

    // ─── Helpers ──────────────────────────────────────────────────────

    function _createJob() internal {
        vm.deal(client, TOTAL_PAYMENT);
        vm.prank(client);
        milestone.createJob{value: TOTAL_PAYMENT}(freelancer, MILESTONES, ETH_PER_MILESTONE);
    }

    function _completeAllMilestones() internal {
        for (uint256 i = 0; i < MILESTONES; i++) {
            vm.prank(freelancer);
            milestone.tickMilestone(1);

            vm.prank(client);
            milestone.confirmMilestone(1);
        }
    }
}
