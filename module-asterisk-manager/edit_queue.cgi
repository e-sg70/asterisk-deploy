#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit a queue

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'q_title'}, "", undef, 1, 1);
&acl_can('queues') || &error($text{'eacl'});

my $name = $in{'name'};
my $q;
my $create = 1;
if ($name ne '') {
	$create = 0;
	$q = &get_queue($name);
	&error(&text('q_enoexists', &html_escape($name))) if (!$q);
	}
else {
	$q = { 'name' => '', 'strategy' => 'ringall', 'timeout' => 15,
	       'wrapuptime' => 5, 'musicclass' => 'default',
	       'maxcalls' => '', 'members' => [ ] };
	}

print &ui_form_start("save_queue.cgi", "post");
print &ui_hidden("create", $create);
print &ui_table_start($create ? $text{'q_create'} : $text{'q_edit'});
if (!$create) {
	print &ui_table_row($text{'q_name'},
		"<b>".&html_escape($name)."</b>");
	print &ui_hidden("name", $name);
	}
else {
	print &ui_table_row($text{'q_name'},
		&ui_textbox("name", $q->{'name'}, 20));
	}
print &ui_table_row($text{'q_strategy'},
	&ui_select("strategy", $q->{'strategy'},
		[ [ 'ringall', $text{'q_s_ringall'} ],
		  [ 'leastrecent', $text{'q_s_leastrecent'} ],
		  [ 'fewestcalls', $text{'q_s_fewestcalls'} ],
		  [ 'random', $text{'q_s_random'} ],
		  [ 'rrmemory', $text{'q_s_rrmemory'} ],
		  [ 'linear', $text{'q_s_linear'} ] ]));
print &ui_table_row($text{'q_timeout'},
	&ui_textbox("timeout", $q->{'timeout'}, 5));
print &ui_table_row($text{'q_wrap'},
	&ui_textbox("wrapuptime", $q->{'wrapuptime'}, 5));
print &ui_table_row($text{'q_music'},
	&ui_textbox("musicclass", $q->{'musicclass'}, 15));
print &ui_table_row($text{'q_maxcalls'},
	&ui_textbox("maxcalls", $q->{'maxcalls'}, 5).
	" &nbsp; ".$text{'q_maxcalls_hint'});
print &ui_table_row($text{'q_members'},
	&ui_textarea("members", join("\n", @{$q->{'members'}}), 50, 6).
	" &nbsp; ".$text{'q_members_hint'});
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

if (!$create) {
	print &ui_form_start("delete_queue.cgi", "post");
	print &ui_hidden("name", $name);
	print &ui_form_end([ [ 'confirm', $text{'q_delete'} ] ]);
	}

&ui_print_footer("queues.cgi", $text{'q_return'});
