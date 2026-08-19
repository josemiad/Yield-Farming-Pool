// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/YieldFarmingPool.sol";
import "./mocks/MockToken.sol";

contract YieldFarmingPoolTest is Test {
    YieldFarmingPool public pool;
    MockToken public rewardToken;
    MockToken public stakingToken;

    address public owner = address(1);
    address public user1 = address(2);
    address public user2 = address(3);

    function setUp() public {
        vm.startPrank(owner);
        
        // Deploy tokens
        rewardToken = new MockToken("Reward Token", "RWD", 1000000);
        stakingToken = new MockToken("Staking Token", "STK", 1000000);
        
        // Deploy Pool
        pool = new YieldFarmingPool(address(rewardToken));
        
        // Give pool some reward tokens
        rewardToken.mint(address(pool), 100000 * 10**18);

        // Give users some staking tokens
        stakingToken.mint(user1, 1000 * 10**18);
        stakingToken.mint(user2, 1000 * 10**18);
        
        vm.stopPrank();
    }

    function test_CreatePool() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        
        assertTrue(poolId != bytes32(0), "Pool should be created");
        vm.stopPrank();
    }

    function test_Stake() public {
        // 1. Owner creates the pool
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        vm.stopPrank();

        // 2. User1 prepares to stake
        uint256 stakeAmount = 100 * 10**18;
        
        vm.startPrank(user1);
        // Approve pool to spend User1's tokens
        stakingToken.approve(address(pool), stakeAmount);
        
        // 3. User1 stakes
        pool.stake(poolId, stakeAmount);
        vm.stopPrank();

        // 4. Verifications
        // Check pool's totalStaked
        (, uint256 totalStaked, , , , ) = pool.pools(poolId);
        assertEq(totalStaked, stakeAmount, "Total staked in pool should equal stakeAmount");
        
        // Check user's UserInfo struct
        (uint256 userAmount, , ) = pool.userInfo(poolId, user1);
        assertEq(userAmount, stakeAmount, "User amount should equal stakeAmount");

        // Check token balances
        assertEq(stakingToken.balanceOf(address(pool)), stakeAmount, "Pool should hold the staked tokens");
        assertEq(stakingToken.balanceOf(user1), (1000 * 10**18) - stakeAmount, "User1 balance should decrease");
    }

    function test_Withdraw() public {
        // 1. Owner creates the pool
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        vm.stopPrank();

        // 2. User1 stakes
        uint256 stakeAmount = 100 * 10**18;
        vm.startPrank(user1);
        stakingToken.approve(address(pool), stakeAmount);
        pool.stake(poolId, stakeAmount);
        
        // 3. User1 withdraws half
        uint256 withdrawAmount = 50 * 10**18;
        pool.withdraw(poolId, withdrawAmount);
        vm.stopPrank();

        // 4. Verifications
        // Check pool's totalStaked
        (, uint256 totalStaked, , , , ) = pool.pools(poolId);
        assertEq(totalStaked, stakeAmount - withdrawAmount, "Total staked in pool should decrease");
        
        // Check user's UserInfo struct
        (uint256 userAmount, , ) = pool.userInfo(poolId, user1);
        assertEq(userAmount, stakeAmount - withdrawAmount, "User amount should decrease");

        // Check token balances
        assertEq(stakingToken.balanceOf(address(pool)), stakeAmount - withdrawAmount, "Pool token balance should decrease");
        assertEq(stakingToken.balanceOf(user1), (1000 * 10**18) - stakeAmount + withdrawAmount, "User1 balance should increase");
    }

    function test_Rewards() public {
        // 1. Owner creates the pool con un rate de 100 tokens por segundo
        uint256 rewardRate = 100 * 10**18;
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), rewardRate);
        vm.stopPrank();

        // 2. User1 deposits 100 staking tokens
        uint256 stakeAmount = 100 * 10**18;
        vm.startPrank(user1);
        stakingToken.approve(address(pool), stakeAmount);
        pool.stake(poolId, stakeAmount);
        vm.stopPrank();

        // 3. 10 seconds pass
        skip(10);

        // At this point, rewards should be: 10 seconds * (100 * 10**18) = 1000 * 10**18 rewards
        // All for user1, so they should have 1000 * 10**18 pending rewards
        
        vm.startPrank(user1);
        uint256 balanceBefore = rewardToken.balanceOf(user1);
        pool.claimRewards(poolId);
        uint256 balanceAfter = rewardToken.balanceOf(user1);
        vm.stopPrank();

        uint256 claimed = balanceAfter - balanceBefore;
        assertEq(claimed, 1000 * 10**18, "User1 should claim exactly 1000 reward tokens for 10 seconds");

        // 4. Another 10 seconds pass and User2 deposits
        skip(10);

        vm.startPrank(user2);
        uint256 user2Stake = 100 * 10**18;
        stakingToken.approve(address(pool), user2Stake);
        pool.stake(poolId, user2Stake);
        vm.stopPrank();

        // 5. Another 10 seconds pass
        skip(10);

        // Now User1 should earn for the first 10s (alone) + half of the next 10s (with User2)
        // User1 earns: (10 * 100 * 10**18) + (10 * 100 * 10**18 / 2) = 1500 * 10**18
        vm.startPrank(user1);
        balanceBefore = rewardToken.balanceOf(user1);
        pool.claimRewards(poolId);
        balanceAfter = rewardToken.balanceOf(user1);
        vm.stopPrank();

        claimed = balanceAfter - balanceBefore;
        assertEq(claimed, 1500 * 10**18, "User1 should claim correctly after another user joins");
    }

    function test_RevertCreatePool() public {
        vm.startPrank(owner);
        vm.expectRevert("Invalid token address");
        pool.createPool(address(0), 100);

        vm.expectRevert("Reward must be possitive");
        pool.createPool(address(stakingToken), 0);
        vm.stopPrank();
    }

    function test_CreatePoolExists() public {
        vm.startPrank(owner);
        pool.createPool(address(stakingToken), 100);
        vm.expectRevert("Pool already exists");
        pool.createPool(address(stakingToken), 100);
        vm.stopPrank();
    }

    function test_RevertStake() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        vm.stopPrank();

        vm.startPrank(user1);
        vm.expectRevert("Amount must be possitive");
        pool.stake(poolId, 0);
        vm.stopPrank();
    }

    function test_RevertWithdraw() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100);
        pool.stake(poolId, 100);

        vm.expectRevert("Amount must be possitive");
        pool.withdraw(poolId, 0);

        vm.expectRevert("Insufficient staked amount");
        pool.withdraw(poolId, 200);
        vm.stopPrank();
    }

    function test_RevertClaimRewards() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100);
        pool.stake(poolId, 100);

        vm.expectRevert("No rewards to claim");
        pool.claimRewards(poolId);
        vm.stopPrank();
    }

    function test_InactivePool() public {
        bytes32 randomPoolId = bytes32(uint256(123));
        
        vm.startPrank(user1);
        vm.expectRevert("Pool is not active");
        pool.stake(randomPoolId, 100);

        vm.expectRevert("Pool is not active");
        pool.withdraw(randomPoolId, 100);
        vm.stopPrank();

        vm.startPrank(owner);
        vm.expectRevert("Pool is not active");
        pool.updatePoolRewardRate(randomPoolId, 200);
        vm.stopPrank();
    }

    function test_UpdatePoolRewardRate() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        
        pool.updatePoolRewardRate(poolId, 200);
        (, , uint256 rewardRate, , , ) = pool.pools(poolId);
        assertEq(rewardRate, 200);
        vm.stopPrank();
    }

    function test_Getters() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100);
        
        bytes memory data = pool.getPoolEncodedData(poolId);
        assertTrue(data.length > 0);

        bytes32 hash = pool.getUserHash(poolId, user1);
        assertTrue(hash != bytes32(0));

        uint256 count = pool.getActivePoolsCount();
        assertEq(count, 1);

        bytes32[] memory activePools = pool.getActiveTools();
        assertEq(activePools.length, 1);
        assertEq(activePools[0], poolId);
        vm.stopPrank();
    }

    function test_MockTokenBurn() public {
        vm.startPrank(owner);
        uint256 bal = rewardToken.balanceOf(owner);
        rewardToken.burn(bal);
        assertEq(rewardToken.balanceOf(owner), 0);
        vm.stopPrank();
    }

    function test_RevertConstructor() public {
        vm.expectRevert("Invalid reward token");
        new YieldFarmingPool(address(0));
    }

    function test_RevertOnlyOwner() public {
        vm.startPrank(user1);
        vm.expectRevert(); // Ownable revert
        pool.createPool(address(stakingToken), 100);

        bytes32 dummyId = bytes32(uint256(1));
        vm.expectRevert();
        pool.updatePoolRewardRate(dummyId, 100);
        vm.stopPrank();
    }

    function test_StakeWithPendingRewards() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 200 * 10**18);
        pool.stake(poolId, 100 * 10**18);
        
        skip(10);
        
        // Stake again to trigger if (pending > 0)
        pool.stake(poolId, 100 * 10**18);
        vm.stopPrank();
        
        // Ensure user got rewards transferred
        assertEq(rewardToken.balanceOf(user1), 1000 * 10**18);
    }

    function test_WithdrawWithPendingRewards() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100 * 10**18);
        pool.stake(poolId, 100 * 10**18);
        
        skip(10);
        
        // Withdraw to trigger if (pending > 0)
        pool.withdraw(poolId, 50 * 10**18);
        vm.stopPrank();
        
        // Ensure user got rewards transferred
        assertEq(rewardToken.balanceOf(user1), 1000 * 10**18);
    }

    function test_SafeRewardTransfer_InsufficientBalance() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100 * 10**18);
        pool.stake(poolId, 100 * 10**18);
        
        skip(2000);
        
        pool.claimRewards(poolId);
        vm.stopPrank();
        
        assertEq(rewardToken.balanceOf(user1), 100000 * 10**18);
    }

    function test_Pausable() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        pool.pause();
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100);
        vm.expectRevert(abi.encodeWithSignature("EnforcedPause()"));
        pool.stake(poolId, 100);
        vm.stopPrank();

        vm.startPrank(owner);
        pool.unpause();
        vm.stopPrank();

        vm.startPrank(user1);
        pool.stake(poolId, 100);
        vm.stopPrank();
    }

    function test_EmergencyWithdraw() public {
        vm.startPrank(owner);
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        vm.stopPrank();

        vm.startPrank(user1);
        stakingToken.approve(address(pool), 100 * 10**18);
        pool.stake(poolId, 100 * 10**18);
        vm.stopPrank();

        skip(10); // Accumulate rewards

        // Pause to simulate emergency
        vm.startPrank(owner);
        pool.pause();
        vm.stopPrank();

        // Cannot withdraw normally
        vm.startPrank(user1);
        vm.expectRevert(abi.encodeWithSignature("EnforcedPause()"));
        pool.withdraw(poolId, 100 * 10**18);

        // Can perform emergency withdraw
        uint256 balanceBefore = stakingToken.balanceOf(user1);
        uint256 rewardBefore = rewardToken.balanceOf(user1);
        
        pool.emergencyWithdraw(poolId);
        
        uint256 balanceAfter = stakingToken.balanceOf(user1);
        uint256 rewardAfter = rewardToken.balanceOf(user1);

        assertEq(balanceAfter - balanceBefore, 100 * 10**18, "Should return all staked tokens");
        assertEq(rewardAfter, rewardBefore, "Should NOT claim any rewards");

        // Cannot emergency withdraw again
        vm.expectRevert("No staked amount");
        pool.emergencyWithdraw(poolId);
        
        vm.stopPrank();
    }

    function test_FeesLogic() public {
        vm.startPrank(owner);
        // Set fees to 10 (0.1%) each
        pool.setFees(10, 10);
        pool.setTreasury(address(999));
        
        bytes32 poolId = pool.createPool(address(stakingToken), 100 * 10**18);
        vm.stopPrank();

        // user1 stakes 1000 tokens
        uint256 amountToStake = 1000 * 10**18;
        
        vm.startPrank(user1);
        stakingToken.approve(address(pool), amountToStake);
        pool.stake(poolId, amountToStake);
        vm.stopPrank();

        // Calculations:
        // 0.1% of 1000 = 1 token
        // Treasury gets 1 token
        // Dead address gets 1 token
        // Net staked = 998 tokens

        assertEq(stakingToken.balanceOf(address(999)), 1 * 10**18, "Treasury should receive 0.1% fee");
        assertEq(stakingToken.balanceOf(0x000000000000000000000000000000000000dEaD), 1 * 10**18, "Dead address should receive 0.1% fee");
        
        (uint256 userAmount, ,) = pool.userInfo(poolId, user1);
        assertEq(userAmount, 998 * 10**18, "User should only stake net amount");

        (, uint256 totalStaked, , , , ) = pool.pools(poolId);
        assertEq(totalStaked, 998 * 10**18, "Pool total staked should be net amount");
    }

    function test_RevertSetFeesAndTreasury() public {
        vm.startPrank(owner);
        vm.expectRevert("Fees too high");
        pool.setFees(500, 600); // 11% combined

        vm.expectRevert("Invalid treasury");
        pool.setTreasury(address(0));
        vm.stopPrank();
    }
}
