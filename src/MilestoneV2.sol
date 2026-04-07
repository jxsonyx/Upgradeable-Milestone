// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {MilestoneV1} from "./Milestone.sol";

contract MilestoneV2 is MilestoneV1 {
    mapping(uint256 => bool) public jobCancelled;

    event JobCancelled(uint256 indexed jobId, uint256 refundAmount);

    error NotClient();
    error JobAlreadyCancelled();
    error UnconfirmedMilestonesExist();
    error TransferFailed();

    function cancelJob(uint256 _id) external {
        Job storage j = jobs[_id];

        if (msg.sender != j.client) revert NotClient();
        if (j.status == Status.Completed) revert("Job already completed");
        if (jobCancelled[_id]) revert JobAlreadyCancelled();

        // Protect freelancer: block cancel if they have ticked but unconfirmed milestones
        uint256 paidOut = (j.milestonesTotal * j.ethPerMilestone) - address(this).balance;
        uint256 confirmedCount = paidOut / j.ethPerMilestone;
        uint256 tickedButUnconfirmed = j.milestonesDone - confirmedCount;

        if (tickedButUnconfirmed > 0) revert UnconfirmedMilestonesExist();

        // Refund remaining milestones to client
        uint256 remainingMilestones = j.milestonesTotal - j.milestonesDone;
        uint256 refundAmount = remainingMilestones * j.ethPerMilestone;

        jobCancelled[_id] = true;
        j.status = Status.Completed; // close the job

        if (refundAmount > 0) {
            (bool success,) = j.client.call{value: refundAmount}("");
            if (!success) revert TransferFailed();
        }

        emit JobCancelled(_id, refundAmount);
    }
}
