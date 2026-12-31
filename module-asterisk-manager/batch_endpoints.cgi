#!/usr/local/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Batch endpoint creation: create many internal numbers at once

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'ep_batch_title'}, "", undef, 1, 1);
&acl_can('endpoints') || &error($text{'eacl'});

if ($in{'create'}) {
	my ($ok, $res, $err) = eval { &save_endpoint_batch({
		'start' => $in{'start'},
		'count' => $in{'count'},
		'context' => $in{'context'} ne '' ? $in{'context'} : 'from-internal',
		'codecs' => $in{'codecs'} ne '' ? $in{'codecs'} : 'ulaw alaw opus',
		'password' => $in{'password'},
		'callerid_prefix' => $in{'callerid_prefix'},
		'dtmf' => $in{'dtmf'} ne '' ? $in{'dtmf'} : 'rfc4733',
		'max_contacts' => $in{'max_contacts'} ne '' ? $in{'max_contacts'} : 1,
		'qualify' => $in{'qualify'} ne '' ? $in{'qualify'} : 60,
		'transport' => $in{'transport'},
		'rtp_symmetric' => $in{'rtp_symmetric'},
		'force_rport' => $in{'force_rport'},
		'rewrite_contact' => $in{'rewrite_contact'},
		'direct_media' => $in{'direct_media'},
		'media_encryption' => $in{'media_encryption'},
		}) };
	if ($@ || !$ok) {
		print &ui_alert($@ || $err || $res || 'unknown', 'danger');
		}
	else {
		my $created = $res;
		print &ui_alert(&text('ep_batch_created', scalar(@$created)), 'success');
		print &ui_subheading($text{'ep_batch_list'});
		print &ui_table_start();
		foreach my $c (@$created) {
			print &ui_table_row($c->{'id'},
				"<code>".&html_escape($c->{'password'})."</code>");
			}
		print &ui_table_end();
		print "<p><small>".&html_escape($text{'ep_batch_save_hint'}).
		      "</small></p>" if ($text{'ep_batch_save_hint'});
		}
	}

print &ui_form_start("batch_endpoints.cgi", "post");
print &ui_hidden("create", "1");
print &ui_table_start($text{'ep_batch_title'});
print &ui_table_row($text{'ep_batch_start'},
	&ui_textbox("start", $in{'start'} ne '' ? $in{'start'} : '200', 10));
print &ui_table_row($text{'ep_batch_count'},
	&ui_textbox("count", $in{'count'} ne '' ? $in{'count'} : 10, 6));
print &ui_table_row($text{'ep_batch_context'},
	&ui_textbox("context", $in{'context'} ne '' ? $in{'context'} :
		    'from-internal', 20));
print &ui_table_row($text{'ep_batch_codecs'},
	&ui_textbox("codecs", $in{'codecs'} ne '' ? $in{'codecs'} :
		    'ulaw alaw opus', 30));
print &ui_table_row($text{'ep_batch_prefix'},
	&ui_textbox("callerid_prefix", $in{'callerid_prefix'}, 30));
print &ui_table_row($text{'ep_batch_password'},
	&ui_password("password", "", 30));
print &ui_table_hr();
my @transports = map { [ $_, $_ ] } &list_transports();
print &ui_table_row($text{'ep_transport'},
	&ui_select("transport", $in{'transport'},
		   [ [ '', '-' ], @transports ]));
print &ui_table_row($text{'ep_dtmf'},
	&ui_select("dtmf", $in{'dtmf'} ne '' ? $in{'dtmf'} : 'rfc4733',
		   [ [ 'rfc4733', 'rfc4733' ], [ 'inband', 'inband' ],
		     [ 'info', 'info' ], [ 'auto', 'auto' ] ]));
print &ui_table_row($text{'ep_maxcontacts'},
	&ui_textbox("max_contacts", $in{'max_contacts'} ne '' ?
		    $in{'max_contacts'} : 1, 6));
print &ui_table_row($text{'ep_qualify'},
	&ui_textbox("qualify", $in{'qualify'} ne '' ? $in{'qualify'} : 60, 6));
foreach my $b (['rtp_symmetric','ep_rtpsym','yes'],
	       ['force_rport','ep_forcerport','yes'],
	       ['rewrite_contact','ep_rewrite','yes'],
	       ['direct_media','ep_directmedia','no']) {
	my $v = $in{$b->[0]} ne '' ? $in{$b->[0]} : $b->[2];
	print &ui_table_row($text{$b->[1]},
		&ui_yesno_radio($b->[0], $v eq 'yes' ? 1 : 0));
	}
print &ui_table_row($text{'ep_mediaenc'},
	&ui_select("media_encryption", $in{'media_encryption'} ne '' ?
		   $in{'media_encryption'} : 'no',
		   [ [ 'no', 'no' ], [ 'sdes', 'sdes' ], [ 'dtls', 'dtls' ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'ep_batch_btn'} ] ]);

&ui_print_footer("list_endpoints.cgi", $text{'ep_return'});
