// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";

contract MilestoneV1 is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    uint256 public jobCounter;

    enum Status {
        Not_Completed,
        Completed
    }

    struct Job {
        uint256 id;
        address client;
        address freelancer;
        uint256 milestonesTotal;
        uint256 milestonesDone;
        uint256 ethPerMilestone;
        Status status;
    }

    mapping(uint256 => Job) public jobs;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _owner) public initializer {
        __Ownable_init(_owner);
    }

    function createJob(address _freelancer, uint256 _milestones, uint256 _ethPerMilestone)
        external
        payable
        returns (uint256)
    {
        require(msg.value == _milestones * _ethPerMilestone, "Must fund full contract upfront");

        jobCounter++;
        jobs[jobCounter] = Job({
            id: jobCounter,
            client: msg.sender,
            freelancer: _freelancer,
            milestonesTotal: _milestones,
            milestonesDone: 0,
            ethPerMilestone: _ethPerMilestone,
            status: Status.Not_Completed
        });

        return jobCounter;
    }

    function tickMilestone(uint256 _id) external {
        Job storage j = jobs[_id];
        require(msg.sender == j.freelancer, "Only freelancer can mark milestone");
        require(j.status == Status.Not_Completed, "Job completed");
        require(j.milestonesDone < j.milestonesTotal, "All milestones already done");

        j.milestonesDone += 1;
    }

    function confirmMilestone(uint256 _id) external {
        Job storage j = jobs[_id];
        require(msg.sender == j.client, "Only client can confirm");
        require(j.milestonesDone > 0, "No milestone to confirm");
        require(address(this).balance >= j.ethPerMilestone, "Not enough funds");

        (bool success,) = j.freelancer.call{value: j.ethPerMilestone}("");
        require(success, "Transfer failed");

        if (j.milestonesDone == j.milestonesTotal) {
            j.status = Status.Completed;
        }
    }

    /// @dev Only the owner can authorize an upgrade. Required by UUPS.
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}
}
