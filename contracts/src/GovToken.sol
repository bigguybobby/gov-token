// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GovToken — ERC20 with delegation & vote checkpoints
contract GovToken {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    address public owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => address) public delegates;

    struct Checkpoint {
        uint256 fromBlock;
        uint256 votes;
    }

    mapping(address => Checkpoint[]) public checkpoints;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event DelegateChanged(address indexed delegator, address indexed fromDelegate, address indexed toDelegate);
    event DelegateVotesChanged(address indexed delegate, uint256 previousVotes, uint256 newVotes);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }

    constructor(string memory _name, string memory _symbol, uint256 _initialSupply) {
        require(bytes(_name).length > 0, "empty name");
        require(_initialSupply > 0, "zero supply");
        name = _name;
        symbol = _symbol;
        owner = msg.sender;
        _mint(msg.sender, _initialSupply);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        require(spender != address(0), "zero spender");
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        if (a != type(uint256).max) {
            require(a >= amount, "insufficient allowance");
            allowance[from][msg.sender] = a - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function delegate(address delegatee) external {
        require(delegatee != address(0), "zero delegatee");
        address oldDelegate = delegates[msg.sender];
        delegates[msg.sender] = delegatee;
        emit DelegateChanged(msg.sender, oldDelegate, delegatee);
        _moveDelegates(oldDelegate, delegatee, balanceOf[msg.sender]);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }

    function burn(uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;
        _moveDelegates(delegates[msg.sender], address(0), amount);
        emit Transfer(msg.sender, address(0), amount);
    }

    function getVotes(address account) external view returns (uint256) {
        uint256 len = checkpoints[account].length;
        return len == 0 ? 0 : checkpoints[account][len - 1].votes;
    }

    function getPastVotes(address account, uint256 blockNumber) external view returns (uint256) {
        require(blockNumber < block.number, "not yet determined");
        Checkpoint[] storage cps = checkpoints[account];
        if (cps.length == 0) return 0;
        if (cps[cps.length - 1].fromBlock <= blockNumber) return cps[cps.length - 1].votes;
        if (cps[0].fromBlock > blockNumber) return 0;

        uint256 lo = 0;
        uint256 hi = cps.length - 1;
        while (lo < hi) {
            uint256 mid = (lo + hi + 1) / 2;
            if (cps[mid].fromBlock <= blockNumber) lo = mid; else hi = mid - 1;
        }
        return cps[lo].votes;
    }

    function numCheckpoints(address account) external view returns (uint256) {
        return checkpoints[account].length;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        require(to != address(0), "zero recipient");
        require(balanceOf[from] >= amount, "insufficient balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        _moveDelegates(delegates[from], delegates[to], amount);
        emit Transfer(from, to, amount);
    }

    function _mint(address to, uint256 amount) internal {
        require(to != address(0), "zero recipient");
        totalSupply += amount;
        balanceOf[to] += amount;
        _moveDelegates(address(0), delegates[to], amount);
        emit Transfer(address(0), to, amount);
    }

    function _moveDelegates(address from, address to, uint256 amount) internal {
        if (amount == 0 || from == to) return;
        if (from != address(0)) {
            uint256 len = checkpoints[from].length;
            uint256 oldVotes = len > 0 ? checkpoints[from][len - 1].votes : 0;
            uint256 newVotes = oldVotes - amount;
            _writeCheckpoint(from, oldVotes, newVotes);
        }
        if (to != address(0)) {
            uint256 len = checkpoints[to].length;
            uint256 oldVotes = len > 0 ? checkpoints[to][len - 1].votes : 0;
            uint256 newVotes = oldVotes + amount;
            _writeCheckpoint(to, oldVotes, newVotes);
        }
    }

    function _writeCheckpoint(address account, uint256 oldVotes, uint256 newVotes) internal {
        uint256 len = checkpoints[account].length;
        if (len > 0 && checkpoints[account][len - 1].fromBlock == block.number) {
            checkpoints[account][len - 1].votes = newVotes;
        } else {
            checkpoints[account].push(Checkpoint(block.number, newVotes));
        }
        emit DelegateVotesChanged(account, oldVotes, newVotes);
    }
}
