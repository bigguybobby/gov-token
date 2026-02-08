// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/GovToken.sol";

contract GovTokenTest is Test {
    GovToken tk;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address admin;

    function setUp() public {
        admin = address(this);
        tk = new GovToken("GovToken", "GOV", 1_000_000e18);
    }

    // ─── Constructor ─────────────────────────────────────────────────
    function test_constructor() public view {
        assertEq(tk.name(), "GovToken");
        assertEq(tk.totalSupply(), 1_000_000e18);
        assertEq(tk.balanceOf(admin), 1_000_000e18);
    }
    function test_constructor_emptyName() public { vm.expectRevert("empty name"); new GovToken("", "X", 100); }
    function test_constructor_zeroSupply() public { vm.expectRevert("zero supply"); new GovToken("X", "X", 0); }

    // ─── Transfer ────────────────────────────────────────────────────
    function test_transfer() public {
        tk.transfer(alice, 100e18);
        assertEq(tk.balanceOf(alice), 100e18);
    }
    function test_transfer_zeroRecipient() public { vm.expectRevert("zero recipient"); tk.transfer(address(0), 1); }
    function test_transfer_insufficientBal() public { vm.prank(alice); vm.expectRevert("insufficient balance"); tk.transfer(bob, 1); }

    // ─── Approve + TransferFrom ──────────────────────────────────────
    function test_approve() public { tk.approve(alice, 100e18); assertEq(tk.allowance(admin, alice), 100e18); }
    function test_approve_zeroSpender() public { vm.expectRevert("zero spender"); tk.approve(address(0), 1); }

    function test_transferFrom() public {
        tk.approve(alice, 50e18);
        vm.prank(alice);
        tk.transferFrom(admin, bob, 50e18);
        assertEq(tk.balanceOf(bob), 50e18);
    }
    function test_transferFrom_insufficientAllowance() public {
        vm.prank(alice);
        vm.expectRevert("insufficient allowance");
        tk.transferFrom(admin, bob, 1);
    }
    function test_transferFrom_maxAllowance() public {
        tk.approve(alice, type(uint256).max);
        vm.prank(alice);
        tk.transferFrom(admin, bob, 100e18);
        assertEq(tk.allowance(admin, alice), type(uint256).max); // not decremented
    }

    // ─── Delegation ──────────────────────────────────────────────────
    function test_delegate() public {
        tk.delegate(alice);
        assertEq(tk.delegates(admin), alice);
        assertEq(tk.getVotes(alice), 1_000_000e18);
    }
    function test_delegate_zeroDelegatee() public { vm.expectRevert("zero delegatee"); tk.delegate(address(0)); }

    function test_delegate_transfer_moves_votes() public {
        tk.delegate(admin);
        tk.transfer(alice, 400_000e18);
        vm.prank(alice); tk.delegate(alice);
        assertEq(tk.getVotes(admin), 600_000e18);
        assertEq(tk.getVotes(alice), 400_000e18);
    }

    function test_delegate_redelegate() public {
        tk.delegate(alice);
        assertEq(tk.getVotes(alice), 1_000_000e18);
        tk.delegate(bob);
        assertEq(tk.getVotes(alice), 0);
        assertEq(tk.getVotes(bob), 1_000_000e18);
    }

    // ─── Mint / Burn ─────────────────────────────────────────────────
    function test_mint() public {
        tk.mint(alice, 500e18);
        assertEq(tk.balanceOf(alice), 500e18);
        assertEq(tk.totalSupply(), 1_000_000e18 + 500e18);
    }
    function test_mint_notOwner() public { vm.prank(alice); vm.expectRevert("not owner"); tk.mint(alice, 1); }

    function test_burn() public {
        tk.delegate(admin);
        tk.burn(100e18);
        assertEq(tk.totalSupply(), 1_000_000e18 - 100e18);
        assertEq(tk.getVotes(admin), 1_000_000e18 - 100e18);
    }
    function test_burn_insufficient() public { vm.prank(alice); vm.expectRevert("insufficient balance"); tk.burn(1); }

    // ─── Checkpoints / Past Votes ────────────────────────────────────
    function test_getPastVotes() public {
        tk.delegate(admin);
        uint256 b1 = block.number;
        vm.roll(block.number + 1);
        assertEq(tk.getPastVotes(admin, b1), 1_000_000e18);
    }

    function test_getPastVotes_notYetDetermined() public {
        vm.expectRevert("not yet determined");
        tk.getPastVotes(admin, block.number);
    }

    function test_getPastVotes_noCheckpoints() public {
        vm.roll(block.number + 1);
        assertEq(tk.getPastVotes(alice, block.number - 1), 0);
    }

    function test_getPastVotes_beforeFirst() public {
        vm.roll(block.number + 5);
        tk.delegate(admin);
        vm.roll(block.number + 1);
        assertEq(tk.getPastVotes(admin, 1), 0); // before first checkpoint
    }

    function test_numCheckpoints() public {
        assertEq(tk.numCheckpoints(admin), 0);
        tk.delegate(admin);
        assertEq(tk.numCheckpoints(admin), 1);
    }

    function test_sameBlock_checkpoint() public {
        tk.delegate(admin);
        tk.transfer(alice, 100e18); // same block, should update existing checkpoint
        assertEq(tk.numCheckpoints(admin), 1);
    }

    function test_getVotes_none() public view {
        assertEq(tk.getVotes(alice), 0);
    }
}
