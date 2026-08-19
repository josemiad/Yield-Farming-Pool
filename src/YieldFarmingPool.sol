// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "../lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import "../lib/openzeppelin-contracts/contracts/utils/ReentrancyGuard.sol";
import "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import "../lib/openzeppelin-contracts/contracts/utils/Pausable.sol";

contract YieldFarmingPool is ReentrancyGuard, Ownable, Pausable {
    using SafeERC20 for IERC20;

    struct Pool {
        address token;
        uint256 totalStaked;
        uint256 rewardRate;
        uint256 lastUpdateTime;
        uint256 rewardPerTokenStored;
        bool isActive;

    }

    struct UserInfo {
        uint256 amount;
        uint256 rewardDebt;
        uint256 lastClaimTime;
    }

    IERC20 public immutable rewardToken;

    mapping(bytes32 => Pool) public pools;

    mapping(bytes32 => mapping(address => UserInfo)) public userInfo;

    bytes32[] public activePools;


    event PoolCreated(bytes32 indexed poolId, address indexed token, uint256 rewardRate);
    event Staked(bytes32 indexed poolId, address indexed user, uint256 amount);
    event Withdrawn(bytes32 indexed poolId, address indexed user, uint256 amount);
    event RewardClaimed(bytes32 indexed poolId, address indexed user, uint256 amount);
    event PoolUpdated(bytes32 indexed poolId, uint256 newRewardRate);
    event EmergencyWithdrawn(bytes32 indexed poolId, address indexed user, uint256 amount);
    
    event FeesUpdated(uint256 treasuryFee, uint256 burnFee);
    event TreasuryUpdated(address newTreasury);

    address public treasury;
    uint256 public treasuryFee = 0; // Basis points (10000 = 100%)
    uint256 public burnFee = 0;     // Basis points

    constructor(address _rewardToken) Ownable(msg.sender) {
        require(_rewardToken != address(0), "Invalid reward token");
        rewardToken = IERC20(_rewardToken);
        treasury = msg.sender;
    }

    function _updatePool(bytes32 poolId) internal {
        Pool storage pool = pools[poolId];

        if (pool.totalStaked > 0) {
            uint256 timeElapsed = block.timestamp - pool.lastUpdateTime;
            uint256 rewards = timeElapsed * pool.rewardRate;
            pool.rewardPerTokenStored += rewards * 1e18 / pool.totalStaked;
        }

        pool.lastUpdateTime = block.timestamp;
    }

    function _safeRewardTransfer(address to, uint256 amount) internal {
        uint256 rewardBalance = rewardToken.balanceOf(address(this));
        if (amount > rewardBalance) {
            amount = rewardBalance;
        }


        rewardToken.safeTransfer(to, amount);


    }

    function _calculatePendingRewards(bytes32 poolId, address userAddress) internal view returns(uint256) {
        Pool storage pool = pools[poolId];
        UserInfo storage user = userInfo[poolId][userAddress];

        uint256 rewardPerTokenStored = pool.rewardPerTokenStored;

        if (pool.totalStaked > 0){
            uint256 timeElapsed = block.timestamp - pool.lastUpdateTime;
            uint256 rewards = timeElapsed * pool.rewardRate;
            rewardPerTokenStored += rewards * 1e18 / pool.totalStaked;
        }

        return (user.amount * rewardPerTokenStored / 1e18) - user.rewardDebt;
    }


    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function setFees(uint256 _treasuryFee, uint256 _burnFee) external onlyOwner {
        require(_treasuryFee + _burnFee <= 1000, "Fees too high"); // max 10% combined
        treasuryFee = _treasuryFee;
        burnFee = _burnFee;
        emit FeesUpdated(_treasuryFee, _burnFee);
    }

    function setTreasury(address _treasury) external onlyOwner {
        require(_treasury != address(0), "Invalid treasury");
        treasury = _treasury;
        emit TreasuryUpdated(_treasury);
    }

    function createPool(address token, uint256 rewardRate) external onlyOwner whenNotPaused returns(bytes32 poolId) {
        require(token != address(0), "Invalid token address");
        require(rewardRate > 0, "Reward must be possitive");

        poolId = keccak256(abi.encodePacked(token,
                                            rewardRate,
                                            block.timestamp,
                                            block.chainid
                                            ));


        require(pools[poolId].token == address(0), "Pool already exists");

        pools[poolId] = Pool({
            token: token,
            totalStaked: 0,
            rewardRate: rewardRate,
            lastUpdateTime: block.timestamp,
            rewardPerTokenStored: 0,
            isActive: true
        });

        activePools.push(poolId);

        emit PoolCreated(poolId, token, rewardRate);
    }

    function stake(bytes32 poolId, uint256 amount) external nonReentrant whenNotPaused {
        Pool storage pool = pools[poolId];
        require(pool.isActive, "Pool is not active");
        require(amount > 0, "Amount must be possitive");

        _updatePool(poolId);

        UserInfo storage user = userInfo[poolId][msg.sender];

        if (user.amount > 0) {
            uint256 pending = _calculatePendingRewards(poolId, msg.sender);
            if (pending > 0) {
                _safeRewardTransfer(msg.sender, pending);
                emit RewardClaimed(poolId, msg.sender, pending);
            }
        }


        uint256 treasuryFeeAmount = (amount * treasuryFee) / 10000;
        uint256 burnFeeAmount = (amount * burnFee) / 10000;
        uint256 netAmount = amount - treasuryFeeAmount - burnFeeAmount;

        IERC20(pool.token).safeTransferFrom(msg.sender, address(this), amount);
        
        if (treasuryFeeAmount > 0) {
            IERC20(pool.token).safeTransfer(treasury, treasuryFeeAmount);
        }
        if (burnFeeAmount > 0) {
            IERC20(pool.token).safeTransfer(0x000000000000000000000000000000000000dEaD, burnFeeAmount);
        }

        user.amount += netAmount;
        user.rewardDebt = user.amount * pool.rewardPerTokenStored / 1e18;
        user.lastClaimTime = block.timestamp;

        pool.totalStaked += netAmount;
        emit Staked(poolId, msg.sender, netAmount);

    }

    function withdraw(bytes32 poolId, uint256 amount) external nonReentrant whenNotPaused {
        Pool storage pool = pools[poolId];
        require(pool.isActive, "Pool is not active");
        require(amount > 0, "Amount must be possitive");

        UserInfo storage user = userInfo[poolId][msg.sender];

        require(user.amount >= amount, "Insufficient staked amount");

        _updatePool(poolId);

        uint256 pending = _calculatePendingRewards(poolId, msg.sender);
        if (pending > 0) {
            _safeRewardTransfer(msg.sender, pending);
            emit RewardClaimed(poolId, msg.sender, pending);
        }

        user.amount -= amount;
        user.rewardDebt = user.amount * pool.rewardPerTokenStored / 1e18;
        pool.totalStaked -= amount;


        IERC20(pool.token).safeTransfer(msg.sender, amount);

        emit Withdrawn(poolId, msg.sender, amount);

    }

    function claimRewards(bytes32 poolId) external nonReentrant whenNotPaused {
        _updatePool(poolId);

        uint256 pending = _calculatePendingRewards(poolId, msg.sender);
        require(pending > 0, "No rewards to claim");

        UserInfo storage user = userInfo[poolId][msg.sender];

        Pool storage pool = pools[poolId];
        user.rewardDebt = user.amount * pool.rewardPerTokenStored / 1e18;
        user.lastClaimTime = block.timestamp;

        _safeRewardTransfer(msg.sender, pending);
        emit RewardClaimed(poolId, msg.sender, pending);
    }

    function updatePoolRewardRate(bytes32 poolId, uint256 newRewardRate) external onlyOwner whenNotPaused {
        Pool storage pool = pools[poolId];
        require(pool.isActive, "Pool is not active");

        _updatePool(poolId);

        pool.rewardRate = newRewardRate;
        emit PoolUpdated(poolId, newRewardRate);
    }

    function emergencyWithdraw(bytes32 poolId) external nonReentrant {
        Pool storage pool = pools[poolId];
        UserInfo storage user = userInfo[poolId][msg.sender];

        uint256 amount = user.amount;
        require(amount > 0, "No staked amount");

        user.amount = 0;
        user.rewardDebt = 0;
        pool.totalStaked -= amount;

        IERC20(pool.token).safeTransfer(msg.sender, amount);

        emit EmergencyWithdrawn(poolId, msg.sender, amount);
    }

    function getPoolEncodedData(bytes32 poolId) external view returns(bytes memory encodedData) {
        Pool storage pool = pools[poolId];

        encodedData = abi.encodePacked(pool.token,
                                       pool.totalStaked,
                                       pool.rewardRate,
                                       pool.lastUpdateTime,
                                       pool.rewardPerTokenStored,
                                       pool.isActive);
    }

    function getUserHash(bytes32 poolId, address user) external pure returns(bytes32 userHash) {
        userHash = keccak256(abi.encodePacked(poolId, user, "YIELD_FARMING_USER"));
    }

    function getActivePoolsCount() external view returns(uint256) {
        return activePools.length;
    }

    function getActiveTools() external view returns(bytes32[] memory) {
        return activePools;
    }




}