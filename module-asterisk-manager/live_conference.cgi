#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Live conference dashboard 2.0 : participants, mute/unmute, kick, invite, lock

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'live_title'}, "", undef, 1, 1);
&acl_can('conferences') || &error($text{'eacl'});

my $name = $in{'name'} ne '' ? $in{'name'} : $in{'name2'};
&error(&text('conf_ename')) if ($name eq '' || !&valid_id($name));

# ===== Actions (POST before render) =====
if ($in{'action'} eq 'mute' && $in{'channel'} ne '') {
	&confbridge_mute($name, $in{'channel'});
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=muted");
	}
elsif ($in{'action'} eq 'unmute' && $in{'channel'} ne '') {
	&confbridge_unmute($name, $in{'channel'});
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=unmuted");
	}
elsif ($in{'action'} eq 'kick' && $in{'channel'} ne '') {
	&confbridge_kick($name, $in{'channel'});
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=kicked");
	}
elsif ($in{'action'} eq 'lock') {
	&confbridge_lock($name, 1);
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=locked");
	}
elsif ($in{'action'} eq 'unlock') {
	&confbridge_lock($name, 0);
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=unlocked");
	}
elsif ($in{'action'} eq 'invite' && $in{'number'} ne '') {
	&confbridge_invite($name, $in{'number'});
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=invited&num=".
		  &urlize($in{'number'}));
	}

# ===== Messages =====
my %msgs = (
	'muted' => 'live_msg_muted', 'unmuted' => 'live_msg_unmuted',
	'kicked' => 'live_msg_kicked', 'locked' => 'live_msg_locked',
	'unlocked' => 'live_msg_unlocked', 'invited' => 'live_msg_invited',
	);
if ($in{'msg'} && $msgs{$in{'msg'}}) {
	print &ui_alert(&text($msgs{$in{'msg'}},
		&html_escape($in{'num'} || '')), 'success');
	}

# ===== Participants table =====
my @ppl = &confbridge_participants($name);
my $live = &confbridge_is_active($name);

print &ui_subheading(&text('live_head', &html_escape($name)).
		     " — ".($live ? $text{'live_active'} : $text{'live_offline'}));

print &ui_columns_start(
	[ $text{'live_participant'}, $text{'live_number'}, $text{'live_type'},
	  $text{'live_status'}, $text{'live_profile'}, "" ]);
foreach my $p (@ppl) {
	my $status = $p->{'muted'} ? $text{'live_muted'} : $text{'live_onair'};
	my $admin  = $p->{'admin'} ? "👑" : "";
	print &ui_columns_row([
		&html_escape($p->{'callerid'} || $p->{'channel'}).$admin,
		&html_escape($p->{'number'} || '-'),
		&html_escape($p->{'type'}),
		$status,
		&html_escape($p->{'profile'}),
		&ui_link("live_conference.cgi?name=".&urlize($name).
			 "&action=mute&channel=".&urlize($p->{'channel'}),
			 $p->{'muted'} ? $text{'live_unmute_btn'} : $text{'live_mute_btn'}).
		" | ".
		&ui_link("live_conference.cgi?name=".&urlize($name).
			 "&action=kick&channel=".&urlize($p->{'channel'}),
			 $text{'live_kick_btn'}),
		]);
	}
print &ui_columns_end();
print "<p>",$text{'live_noparticipants'},"</p>\n" if (!@ppl);

# ===== Groups (stored in groups.json) =====
my @groups = &groups_list();
if (@groups) {
	print &ui_subheading($text{'live_groups'});
	print &ui_form_start("live_conference.cgi", "post");
	print &ui_hidden("name", $name);
	print &ui_hidden("action", "invite_group");
	print &ui_table_start();
	print &ui_table_row($text{'live_group'},
		&ui_select("group", $groups[0]->{'name'},
			   [ map { [ $_->{'name'}, $_->{'name'}." (".
				    scalar(@{$_->{'members'}}).")" ] } @groups ]));
	print &ui_table_end();
	print &ui_form_end([ [ undef, $text{'live_invite_group'} ] ]);
	}
if ($in{'action'} eq 'invite_group' && $in{'group'} ne '') {
	my @members = &groups_get_members($in{'group'});
	&confbridge_invite_group($name, \@members);
	&redirect("live_conference.cgi?name=".&urlize($name)."&msg=invitedgroup&num=".
		  &urlize($in{'group'}));
	}

# ===== Invite form =====
print &ui_form_start("live_conference.cgi", "post");
print &ui_hidden("name", $name);
print &ui_hidden("action", "invite");
print &ui_table_start($text{'live_invite'});
print &ui_table_row($text{'live_number'},
	&ui_textbox("number", "", 15).
	" &nbsp; <small>".$text{'live_invite_hint'}."</small>");
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'live_invite_btn'} ] ]);

# ===== Lock toggle =====
print &ui_form_start("live_conference.cgi", "post");
print &ui_hidden("name", $name);
print &ui_hidden("action", $live && $live->{'locked'} ? "unlock" : "lock");
print &ui_form_end([ [ undef, $live && $live->{'locked'} ?
		       $text{'live_unlock_btn'} : $text{'live_lock_btn'} ] ]);

&ui_print_footer("list_conferences.cgi", $text{'conf_return'});
