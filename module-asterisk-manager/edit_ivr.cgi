#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit an IVR

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'ivr_title'}, "", undef, 1, 1);
&acl_can('ivr') || &error($text{'eacl'});

my $name = $in{'name'};
my $d;
my $create = 1;
if ($name ne '') {
	$create = 0;
	$d = &get_ivr($name);
	&error(&text('ivr_enoexists', &html_escape($name))) if (!$d);
	}
else {
	$d = { 'name' => '', 'greeting' => '', 'timeout' => 5,
	       'options' => [ ], 'invalid' => '', 'timeout_target' => '',
	       'operator' => '' };
	}
# parse options from stored text if editing
my @opts;
if (!$create) {
	foreach my $l (split(/\n/, $d->{'text'})) {
		if ($l =~ /^exten => ([it01-9*#]+),1,Goto\(([^,]+),/) {
			if ($1 =~ /^[0-9*#]+$/) { push(@opts, [ $1, $2 ]); }
			elsif ($1 eq 'i') { $d->{'invalid'} = $2; }
			elsif ($1 eq 't') { $d->{'timeout_target'} = $2; }
			elsif ($1 eq '0') { $d->{'operator'} = $2; }
			}
		elsif ($l =~ /Background\(([^)]+)\)/) {
			$d->{'greeting'} = $1;
			}
		elsif ($l =~ /WaitExten\(([^)]+)\)/) {
			$d->{'timeout'} = $1;
			}
		}
	}

print &ui_form_start("save_ivr.cgi", "post");
print &ui_hidden("create", $create);
print &ui_table_start($create ? $text{'ivr_create'} : $text{'ivr_edit'});
if (!$create) {
	print &ui_table_row($text{'ivr_name'},
		"<b>".&html_escape($name)."</b>");
	print &ui_hidden("name", $name);
	}
else {
	print &ui_table_row($text{'ivr_name'},
		&ui_textbox("name", $d->{'name'}, 20).
		" &nbsp; ".$text{'ivr_name_hint'});
	}
print &ui_table_row($text{'ivr_greeting'},
	&ui_textbox("greeting", $d->{'greeting'}, 30).
	" &nbsp; ".$text{'ivr_greeting_hint'});
print &ui_table_row($text{'ivr_timeout'},
	&ui_textbox("timeout", $d->{'timeout'}, 5));

# options rows
my @opts2 = @opts;
push(@opts2, [ '', '' ]) while (@opts2 < 5);
push(@opts2, [ '', '' ]);
print &ui_table_hr();
print &ui_table_span("<b>".$text{'ivr_options'}."</b>");
for(my $i=0; $i<@opts2; $i++) {
	print &ui_table_row(($i == 0 ? $text{'ivr_opt'} : '&nbsp;'),
		&ui_textbox("opt_digit_$i", $opts2[$i][0], 4)." = ".
		&ui_textbox("opt_target_$i", $opts2[$i][1], 25));
	}
print &ui_table_hr();
print &ui_table_row($text{'ivr_operator'},
	&ui_textbox("operator", $d->{'operator'}, 20).
	" &nbsp; ".$text{'ivr_operator_hint'});
print &ui_table_row($text{'ivr_invalid'},
	&ui_textbox("invalid", $d->{'invalid'}, 20));
print &ui_table_row($text{'ivr_timeout_target'},
	&ui_textbox("timeout_target", $d->{'timeout_target'}, 20));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

if (!$create) {
	print &ui_form_start("delete_ivr.cgi", "post");
	print &ui_hidden("name", $name);
	print &ui_form_end([ [ 'confirm', $text{'del'} ] ]);
	}

&ui_print_footer("ivr.cgi", $text{'ivr_return'});
